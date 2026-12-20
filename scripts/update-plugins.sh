#!/bin/sh
# Move each external plugin of the version list to the latest upstream commit that changed its folder, and write
# the same commit into the marketplace (README「プラグイン」). Run it from a clone, then send the change as a pull
# request: the evals measure it before `stable` moves (INV-12).
# Usage: update-plugins.sh [versions.txt] [marketplace.json]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
list=${1:-versions.txt}
market=${2:-.claude-plugin/marketplace.json}
work=$(mktemp -d "${TMPDIR:-/tmp}/uskn-update-plugins.XXXXXX")
trap 'rm -rf "$work"' EXIT INT TERM
today=$(date +%Y-%m-%d)

# version DIR: the version in the plugin manifest of DIR, or none.
version() {
  sed -n 's/^[[:space:]]*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$1/.claude-plugin/plugin.json" 2>/dev/null |
    head -n 1
}

awk '$1 == "plugin" { print $2, $3, $7 }' "$list" >"$work/plugins"
while read -r name old url; do
  repo=${url%%#*}
  path=${url#*#}
  [ "$path" = "$url" ] && path=.
  d="$work/$name"
  git clone -q --filter=blob:none --no-checkout "$repo" "$d"
  new=$(git -C "$d" log -1 --format=%H HEAD -- "$path")
  [ -n "$new" ] || { echo "update-plugins: $repo has no commit that changes $path" >&2; exit 1; }
  if [ "$new" = "$old" ]; then
    echo "update-plugins: $name is at the latest commit ($old)"
    continue
  fi
  git -C "$d" -c advice.detachedHead=false checkout -q "$old" -- "$path"
  was=$(version "$d/$path")
  git -C "$d" -c advice.detachedHead=false checkout -q "$new" -- "$path"
  now=$(version "$d/$path")
  awk -v n="$name" -v sha="$new" -v day="$today" '
    $1 == "plugin" && $2 == n { $3 = sha; $5 = day }
    { print }
  ' "$list" >"$work/list"
  cp "$work/list" "$list"
  sed "s/\"$old\"/\"$new\"/" "$market" >"$work/market"
  cp "$work/market" "$market"
  echo "update-plugins: $name $old -> $new"
  git -C "$d" log --oneline "$old..$new" -- "$path" | sed 's/^/  /'
  if [ -n "$now" ] && [ "$now" = "$was" ]; then
    echo "update-plugins: $name keeps version $now, so Claude Code keeps an installed copy; after stable moves, run"
    echo "  claude plugin uninstall $name@uskn-harness && claude plugin install $name@uskn-harness"
  fi
done <"$work/plugins"
sh "$here/check-versions.sh" "$list" /dev/null "$market"
