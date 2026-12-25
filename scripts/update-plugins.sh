#!/bin/sh
# Move each external skill and plugin of the version list (kinds `skill`, `plugin`, `optional`, and `trial`) to the
# newest upstream commit that changed its folder and has been out for WAIT_DAYS days, and write a plugin's commit into
# the marketplace too (README「外部のスキルとプラグイン」). The nightly loop runs it once a week and merges the change
# without a person (scripts/loop-pins.sh, INV-12), so every check here stands in for one who reads the change.
#   - The days: an attack through an upstream is mostly found within days. The dates of a commit are its author's to
#     write, so the days count from the one when the loop first saw it on the upstream's default branch. Without
#     that record, as in another clone, no pin moves.
#   - The upstream has not taken the change back since: a bad commit stays in the history under its revert.
#   - Nothing new runs by itself, or is allowed to run, and no limit on that is gone (plugins-lib.sh self_run). Where
#     code runs by itself already, nothing but the Markdown and the manifest changed.
#   - A trial ships no hooks: every hook event its upstream declares is set to an empty list in its marketplace
#     entry, and it ships no mod, which an entry cannot turn off.
#   - The skills that a marketplace entry lists are there.
#   - The npm and PyPI packages and the domains that its text names exist (scripts/check-names.sh). A name that does
#     not, anyone could register.
# An entry that fails a check keeps its pin, and the run ends with the list of those, and fails: a person reads the
# change, and moves the pin with --now, which passes over the first three.
# Usage: update-plugins.sh [--now NAME[@COMMIT]] [--report FILE] [versions.txt] [marketplace.json]
#   --now     move NAME alone, to COMMIT (default: the upstream's newest commit). A COMMIT that is not newer than the
#             pinned one is where NAME stays, with `stay` in the platform field of its line, until the next --now;
#             after STALE_DAYS days the run ends with NAME in the list, as for a check.
#   --report  write into FILE, once the run got through every entry, what moved and what a person must read, one line
#             each, tab-separated:
#               moved NAME KIND OLD NEW URL DAY-FIRST-SEEN FILES-CHANGED SAME-VERSION (yes or no)
#               held NAME KIND OLD NEW URL REASON
#   USKN_LOOP_STATE, USKN_LOOP_TODAY: as for loop.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/loop-lib.sh
. "$here/loop-lib.sh"
# shellcheck source=scripts/plugins-lib.sh
. "$here/plugins-lib.sh"

now=
report=
while [ $# -gt 0 ]; do
  case $1 in
    --now) now=${2:?update-plugins: --now needs a name}; shift 2 ;;
    --report) report=${2:?update-plugins: --report needs a file}; shift 2 ;;
    *) break ;;
  esac
done
list=${1:-versions.txt}
market=${2:-.claude-plugin/marketplace.json}
today=${USKN_LOOP_TODAY:-$(date -u +%Y-%m-%d)}
cutoff=$(days_before "$today" "$WAIT_DAYS")
work=$(mktemp -d "${TMPDIR:-/tmp}/uskn-update-plugins.XXXXXX")
trap 'rm -rf "$work"' EXIT INT TERM
: >"$work/problems"
: >"$work/report"
cat "$state/loop/upstreams" >"$work/seen" 2>/dev/null || true
# An upstream that is gone, or that stalls, must not hold the run.
export GIT_TERMINAL_PROMPT=0 GIT_HTTP_LOW_SPEED_LIMIT=1000 GIT_HTTP_LOW_SPEED_TIME=60

# The functions below work on one entry of the list: its `kind`, `name`, `old` (the pinned commit), `checked` (the date),
# `mark` (`stay`, or `-`), `url`, `repo` and `path` (the two parts of the url), `d` (a clone of the repository), `tip`
# (the upstream's newest commit), and `new` (the commit the pin would move to).

# hold COMMIT REASON: the pin does not move to COMMIT, and a person must read why.
hold() {
  printf '%s %s: %s\n' "$name" "${1%"${1#???????}"}" "$2" >>"$work/problems"
  printf 'held\t%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$kind" "$old" "$1" "$url" "$2" >>"$work/report"
}

# in_history COMMIT [OF]: succeed when COMMIT is OF (default: the upstream's newest commit) or an ancestor of it.
in_history() {
  git -C "$d" merge-base --is-ancestor "$1" "${2:-$tip}" 2>/dev/null
}

# has_folder COMMIT: succeed when COMMIT holds the folder, as a folder and not as a link.
has_folder() {
  [ "$(git -C "$d" cat-file -t "$1:./$path" 2>/dev/null)" = tree ]
}

# aged: print the newest commit that the record shows on the upstream's default branch WAIT_DAYS or more days ago, and
# that is still in the branch's history.
aged() {
  awk -v repo="$repo" -v cutoff="$cutoff" '
    $2 == repo && $1 <= cutoff { sha[++n] = $3 }
    END { for (; n > 0; n--) print sha[n] }
  ' "$work/seen" | while read -r c; do
    if in_history "$c"; then
      echo "$c"
      break
    fi
  done
}

# inspect COMMIT: put the folder of COMMIT in the clone's working tree, and write what it runs by itself, the names its
# text gives, and its version, into $work/runs-COMMIT, $work/names-COMMIT, and $work/version-COMMIT.
inspect() {
  if [ "$path" = . ]; then
    find "$d" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
  else
    rm -rf "${d:?}/${path:?}"
  fi
  mkdir -p "$d/$path"
  if has_folder "$1"; then
    git -C "$d" checkout -q "$1" -- "$path"
  fi
  {
    self_run "$d/$path"
    # A submodule brings files that are not in the folder, and a link can lead out of it.
    git -C "$d" ls-tree -r "$1" -- "$path" |
      sed -n 's/^160000 commit \([0-9a-f]*\)	/submodule \1 /p; s/^120000 blob \([0-9a-f]*\)	/link \1 /p'
  } | LC_ALL=C sort -u >"$work/runs-$1"
  sh "$here/check-names.sh" --list "$d/$path" | LC_ALL=C sort >"$work/names-$1"
  sed -n 's/^[[:space:]]*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$d/$path/.claude-plugin/plugin.json" \
    2>/dev/null | head -n 1 >"$work/version-$1"
}

# The checks: each prints the reasons that the pin must not move, one a line, and nothing when there is none.

# taken_back: what the upstream's newest commit takes back of the change from the pinned commit to the new one: a line
# that the change dropped is back; a line that it added is gone, with nothing or with less in its place; or a package
# or a domain that it brought in is no longer named. A line that was only rewritten since is not taken back, or the
# pin of a busy upstream would never move.
taken_back() {
  if {
    git -C "$d" diff -U0 -a --no-renames --no-ext-diff --no-textconv --no-color "$old" "$new" -- "$path"
    echo since
    git -C "$d" diff -U0 -a --no-renames --no-ext-diff --no-textconv --no-color "$new" "$tip" -- "$path"
  } | LC_ALL=C awk '
    BEGIN { later = 0 }
    $0 == "since" { later = 1 }
    /^(since$|diff --git )/ { hunk = 0; next }
    /^@@ / {
      hunk = 1
      split($2 ",1", a, ","); split($3 ",1", b, ",")
      fewer = (a[2] + 0 > b[2] + 0)
      next
    }
    !hunk || !/^[+-]/ { next }
    {
      line = substr($0, 2)
      # A blank line, or one of marks alone, as a brace or a fence, says nothing.
      if (line ~ /^[ -\/:-@\[-`{-~\t\r]*$/) next
      count[later, line] += /^\+/ ? 1 : -1
      if (later && (fewer || /^\+/)) back[line] = 1
    }
    END {
      for (l in back) if (count[0, l] * count[1, l] < 0) found = 1
      exit !found
    }
  '; then
    echo "its upstream has since taken back part of the change"
  fi
  LC_ALL=C comm -23 "$work/names-$new" "$work/names-$old" | LC_ALL=C comm -23 - "$work/names-$tip" |
    sed 's/^/its upstream has since dropped the name that the change brought in: /'
}

# more_by_itself: what the change adds to what runs, or may run, with nobody asked.
more_by_itself() {
  # The hook events that the marketplace entry sets to an empty list do not run.
  entry_emptied "$market" "$name" >"$work/emptied"
  awk '
    FILENAME == ARGV[1] { off[$0] = 1; next }
    $1 == "limit" { next }
    $1 " " $2 == "run hook" && ($3 in off) { next }
    $1 == "manifest" && split($2, p, "/") && p[2] == "hooks" && ((p[3] in off) || (p[4] in off)) { next }
    { print }
  ' "$work/emptied" "$work/runs-$new" >"$work/on"
  LC_ALL=C comm -23 "$work/on" "$work/runs-$old" | sed 's/^/adds what runs, or may run, by itself: /'
  LC_ALL=C comm -13 "$work/runs-$new" "$work/runs-$old" | while IFS='	' read -r what file limit; do
    if [ "$what" = limit ] && [ -e "$d/$path/$file" ]; then printf 'changes a limit of %s: %s\n' "$file" "$limit"; fi
  done
  # The code can be in any of its files but the Markdown and the manifest, which are listed above line by line.
  if grep -Eq '^(run|command|allow) ' "$work/on" &&
    [ -n "$(git -C "$d" diff --name-only --no-renames "$old" "$new" -- "$path" ':(exclude,icase)*.md' \
      ":(exclude)$path/.claude-plugin/plugin.json")" ]; then
    echo "has code that runs by itself, and files besides its Markdown and its manifest changed"
  fi
}

# trial_hooks: what a trial's upstream runs that its marketplace entry does not turn off.
trial_hooks() {
  plugin_hooks "$d/$path" >"$work/declared"
  entry_emptied "$market" "$name" >"$work/emptied"
  while read -r ev; do
    if [ "$ev" = modules ]; then
      echo "ships a mod, which the marketplace entry cannot turn off"
    elif ! grep -qxF -- "$ev" "$work/emptied"; then
      echo "the hook event $ev is not set to [] in the marketplace entry"
    fi
  done <"$work/declared"
}

# missing_skills: the skills that the marketplace entry lists and the folder does not hold.
missing_skills() {
  entry_field "$market" "$name" skills | sed -n 's/^[0-9]*	string://p' | while read -r s; do
    [ -e "$d/$path/$s" ] || echo "the marketplace entry lists the skill $s, which is not there"
  done
}

# missing_names: the packages and the domains that the text of the folder names and that do not exist.
missing_names() {
  sh "$here/check-names.sh" "$d/$path" | while read -r verdict what which; do
    case $verdict in
      missing) echo "names the $what $which, which does not exist" ;;
      *) echo "update-plugins: could not check the $what $which that $name names" >&2 ;;
    esac
  done
}

# write_pin: write the new commit into the version list and, for a plugin, into the marketplace.
write_pin() {
  awk -v n="$name" -v k="$kind" -v sha="$new" -v day="$today" -v mark="$mark" '
    $2 == n && $1 == k { $3 = sha; $5 = day; $6 = mark }
    { print }
  ' "$list" >"$work/list"
  cp "$work/list" "$list"
  [ "$kind" != skill ] || return 0
  # Only this entry's sha: another plugin of the same repository can be pinned at the same commit.
  awk -v n="\"name\": \"$name\"" -v from="\"sha\": \"$old\"" -v to="\"sha\": \"$new\"" '
    index($0, "\"name\":") { mine = (index($0, n) > 0) }
    mine && (i = index($0, from)) { $0 = substr($0, 1, i - 1) to substr($0, i + length(from)) }
    { print }
  ' "$market" >"$work/market"
  cp "$work/market" "$market"
}

# move KIND NAME COMMIT DATE MARK URL: move one entry's pin, or say why it stays.
move() {
  kind=$1 name=$2 old=$3 checked=$4 mark=$5 url=$6
  repo=${url%%#*}
  path=${url#*#}
  [ "$path" != "$url" ] || path=.
  d="$work/clone-$name"
  # A link is checked out as a plain file, so nothing here reads, and prints, a file of this machine through one.
  if ! git clone -q --filter=blob:none --no-checkout -c gc.auto=0 -c core.symlinks=false "$repo" "$d"; then
    hold "$old" "its upstream cannot be read"
    return
  fi
  tip=$(git -C "$d" rev-parse HEAD)
  if ! in_history "$old"; then
    hold "$old" "the pinned commit is not in the history of its upstream's default branch"
    return
  fi
  # The pin moves to the newest commit that changed the folder: after the pinned one, or, up to the one that a person
  # named, at any time.
  case $now in
    '')
      to=
      if [ "$mark" != stay ]; then to=$(aged); fi
      # The aged commit can lack the pinned one, which came in later from a side branch.
      if [ -n "$to" ] && in_history "$old" "$to"; then range=$old..$to; else range=; fi
      ;;
    *@*)
      range=${now#*@}
      in_history "$range" || { echo "update-plugins: $range is not a commit of $repo" >&2; exit 1; }
      ;;
    *) range=$old..$tip ;;
  esac
  new=
  if [ -n "$range" ]; then new=$(git -C "$d" log -1 --first-parent --format=%H "$range" -- "$path"); fi
  case $now in
    '') ;;
    *@*)
      [ -n "$new" ] || { echo "update-plugins: $range is from before the folder $path" >&2; exit 1; }
      if in_history "$new" "$old"; then mark=stay; else mark=-; fi
      ;;
    *) mark=- ;;
  esac
  # A commit that holds the same files as the pinned one is not a move.
  if [ -z "$new" ] || git -C "$d" diff --quiet "$old" "$new" -- "$path"; then new=$old; fi
  if ! has_folder "$new"; then
    hold "$new" "its upstream has removed the folder $path"
    return
  fi

  inspect "$old"
  inspect "$tip"
  inspect "$new"
  {
    if [ "$new" != "$old" ] && [ -z "$now" ]; then
      taken_back
      more_by_itself
    fi
    if [ "$kind" = trial ]; then trial_hooks; fi
    if [ "$kind" != skill ]; then missing_skills; fi
    missing_names
  } >"$work/reasons"
  if [ -s "$work/reasons" ]; then
    while read -r reason; do hold "$new" "$reason"; done <"$work/reasons"
    [ "$new" = "$old" ] || echo "update-plugins: $name stays at $old"
    return
  fi
  if [ "$new" = "$old" ]; then
    if [ -n "$now" ]; then write_pin; fi
    if [ "$mark" = stay ]; then
      echo "update-plugins: $name stays at $old until a person moves it with --now"
      if [ -z "$now" ] && days_since "$checked" "$STALE_DAYS"; then
        hold "$old" "a person left it at this commit on $checked; update-plugins.sh --now $name moves it on"
      fi
    elif git -C "$d" diff --quiet "$old" "$tip" -- "$path"; then
      echo "update-plugins: $name is at the latest commit"
    else
      echo "update-plugins: $name waits: nothing newer is known to have been out for $WAIT_DAYS days"
    fi
    return
  fi

  write_pin
  first=-
  while read -r day where c; do
    if [ "$where" = "$repo" ] && in_history "$new" "$c"; then
      first=$day
      break
    fi
  done <"$work/seen"
  files=$(git -C "$d" diff --name-only --no-renames "$old" "$new" -- "$path" | wc -l | tr -d ' ')
  same=no
  if [ -s "$work/version-$new" ] && cmp -s "$work/version-$old" "$work/version-$new"; then same=yes; fi
  printf 'moved\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$kind" "$old" "$new" "$url" "$first" "$files" "$same" \
    >>"$work/report"
  echo "update-plugins: $name $old -> $new"
  git -C "$d" log --oneline "$old..$new" -- "$path" | sed 's/^/  /'
  if [ "$mark" = stay ]; then echo "update-plugins: $name stays there until a person moves it with --now"; fi
  if [ "$same" = yes ]; then
    echo "update-plugins: $name keeps its version, so Claude Code keeps an installed copy; once this is merged, run"
    echo "  claude plugin uninstall $name@uskn-harness && claude plugin install $name@uskn-harness"
  fi
}

awk -v only="${now%%@*}" '$1 ~ /^(skill|plugin|optional|trial)$/ && (only == "" || $2 == only) { print $1, $2, $3, $5, $6, $7 }' \
  "$list" >"$work/entries"
if [ -n "$now" ] && [ ! -s "$work/entries" ]; then
  echo "update-plugins: $list has no external skill or plugin named ${now%%@*}" >&2
  exit 1
fi
while read -r a b c t m u; do
  move "$a" "$b" "$c" "$t" "$m" "$u" </dev/null
done <"$work/entries"
sh "$here/check-versions.sh" "$list" /dev/null "$market"
[ -z "$report" ] || cp "$work/report" "$report"
if [ -s "$work/problems" ]; then
  echo "update-plugins: these keep their pins until a person has read the change (--now NAME moves one of them):"
  sed 's/^/  /' "$work/problems"
  exit 1
fi
