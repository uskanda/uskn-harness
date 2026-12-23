#!/bin/sh
# Move each external plugin of the version list (kinds `plugin`, `optional`, and `trial`) to the latest upstream
# commit that changed its folder, and write the same commit into the marketplace (README「外部のスキルとプラグイン」).
# Run it from a clone, then send the change as a pull request: the evals measure it before `stable` moves (INV-12).
# Before a pin moves, two checks read the upstream at the commit it would move to, and an entry that fails keeps its
# pin:
#   - A trial ships no hooks: every hook event its upstream declares is set to an empty list in its marketplace
#     entry, and it ships no mod, which an entry cannot turn off.
#   - The npm and PyPI packages and the domains that the text of every pinned external skill and plugin names exist
#     (scripts/check-names.sh). A name that does not, anyone could register.
# The run ends with the list of what failed, and fails.
# Usage: update-plugins.sh [versions.txt] [marketplace.json]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/plugins-lib.sh
. "$here/plugins-lib.sh"
list=${1:-versions.txt}
market=${2:-.claude-plugin/marketplace.json}
work=$(mktemp -d "${TMPDIR:-/tmp}/uskn-update-plugins.XXXXXX")
trap 'rm -rf "$work"' EXIT INT TERM
today=$(date +%Y-%m-%d)
: >"$work/problems"

# version DIR: the version in the plugin manifest of DIR, or none.
version() {
  sed -n 's/^[[:space:]]*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$1/.claude-plugin/plugin.json" 2>/dev/null |
    head -n 1
}

# problems NAME COMMIT DIR KIND: print what keeps NAME at COMMIT, checked out in DIR, from being pinned.
problems() {
  if [ "$4" = trial ]; then
    plugin_hooks "$3" >"$work/declared"
    entry_emptied "$market" "$1" >"$work/emptied"
    while read -r ev; do
      if [ "$ev" = modules ]; then
        echo "$1 ${2%"${2#???????}"}: ships a mod, which the marketplace entry cannot turn off"
      elif ! grep -qx "$ev" "$work/emptied"; then
        echo "$1 ${2%"${2#???????}"}: the hook event $ev is not set to [] in the marketplace entry"
      fi
    done <"$work/declared"
  fi
  sh "$here/check-names.sh" "$3" | while read -r state kind name; do
    case $state in
      missing) echo "$1 ${2%"${2#???????}"}: names the $kind $name, which does not exist" ;;
      *) echo "update-plugins: could not check the $kind $name that $1 names" >&2 ;;
    esac
  done
}

# An external skill is not moved here, but its text is checked at its pin.
awk '$1 == "skill" { print $2, $3, $7 }' "$list" >"$work/skills"
while read -r name ref url; do
  repo=${url%%#*}
  path=${url#*#}
  [ "$path" = "$url" ] && path=.
  d="$work/skill-$name"
  git clone -q --filter=blob:none --no-checkout -c gc.auto=0 "$repo" "$d"
  git -C "$d" -c advice.detachedHead=false checkout -q "$ref" -- "$path"
  problems "$name" "$ref" "$d/$path" skill >>"$work/problems"
done <"$work/skills"

awk '$1 == "plugin" || $1 == "optional" || $1 == "trial" { print $1, $2, $3, $7 }' "$list" >"$work/plugins"
while read -r kind name old url; do
  repo=${url%%#*}
  path=${url#*#}
  [ "$path" = "$url" ] && path=.
  d="$work/$name"
  git clone -q --filter=blob:none --no-checkout -c gc.auto=0 "$repo" "$d"
  new=$(git -C "$d" log -1 --format=%H HEAD -- "$path")
  [ -n "$new" ] || { echo "update-plugins: $repo has no commit that changes $path" >&2; exit 1; }
  git -C "$d" -c advice.detachedHead=false checkout -q "$old" -- "$path"
  was=$(version "$d/$path")
  if [ "$new" != "$old" ]; then
    # Clear the old files first, so a file the new commit dropped is not read as part of it.
    if [ "$path" = . ]; then
      find "$d" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
    else
      rm -rf "${d:?}/${path:?}"
    fi
    git -C "$d" -c advice.detachedHead=false checkout -q "$new" -- "$path"
  fi
  problems "$name" "$new" "$d/$path" "$kind" >"$work/these"
  if [ -s "$work/these" ]; then
    cat "$work/these" >>"$work/problems"
    [ "$new" = "$old" ] || echo "update-plugins: $name stays at $old"
    continue
  fi
  if [ "$new" = "$old" ]; then
    echo "update-plugins: $name is at the latest commit ($old)"
    continue
  fi
  now=$(version "$d/$path")
  awk -v n="$name" -v sha="$new" -v day="$today" '
    $2 == n && ($1 == "plugin" || $1 == "optional" || $1 == "trial") { $3 = sha; $5 = day }
    { print }
  ' "$list" >"$work/list"
  cp "$work/list" "$list"
  # Only this entry's sha: another plugin of the same repository can be pinned at the same commit.
  awk -v n="\"name\": \"$name\"" -v from="\"sha\": \"$old\"" -v to="\"sha\": \"$new\"" '
    index($0, "\"name\":") { mine = (index($0, n) > 0) }
    mine && (i = index($0, from)) { $0 = substr($0, 1, i - 1) to substr($0, i + length(from)) }
    { print }
  ' "$market" >"$work/market"
  cp "$work/market" "$market"
  echo "update-plugins: $name $old -> $new"
  git -C "$d" log --oneline "$old..$new" -- "$path" | sed 's/^/  /'
  if [ -n "$now" ] && [ "$now" = "$was" ]; then
    echo "update-plugins: $name keeps version $now, so Claude Code keeps an installed copy; after stable moves, run"
    echo "  claude plugin uninstall $name@uskn-harness && claude plugin install $name@uskn-harness"
  fi
done <"$work/plugins"
sh "$here/check-versions.sh" "$list" /dev/null "$market"
if [ -s "$work/problems" ]; then
  echo "update-plugins: these keep their pins; fix the marketplace entry, or leave the pin where it is:"
  sed 's/^/  /' "$work/problems"
  exit 1
fi
