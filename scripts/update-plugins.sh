#!/bin/sh
# Move each external skill and plugin of the version list (kinds `skill`, `plugin`, `optional`, and `trial`) to the
# newest upstream commit that changed its folder, has been out for WAIT_DAYS days, and passes the checks below, and
# write a plugin's commit into the marketplace too (README「固定の更新」). The nightly loop runs it once a week and
# merges the change without a person (scripts/loop-pins.sh, INV-12), so the checks stand in for one who reads it.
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
# An entry of which every such commit fails a check keeps its pin, and the run ends with the list of those, and fails: a
# person reads the change, and moves the pin with --now, which passes over the first three.
# Usage: update-plugins.sh [--now NAME[@COMMIT]] [--report FILE] [versions.txt] [marketplace.json]
#   --now     move NAME alone, to COMMIT (default: the upstream's newest commit). A COMMIT that is not newer than the
#             pinned one is where NAME stays, with `stay` in the platform field of its line, until the next --now;
#             after STALE_DAYS days the run ends with NAME in the list, as for a check.
#   --report  write into FILE, once the run got through every entry, what moved and what a person must read, one line
#             each, tab-separated:
#               moved NAME KIND OLD NEW URL DAY-FIRST-SEEN FILES-CHANGED SAME-VERSION (yes or no)
#               held NAME KIND OLD NEW URL REASON [WHAT-IT-IS-ABOUT]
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

# hold COMMIT REASON: the pin does not move to COMMIT, and a person must read why. After a tab, REASON can go on with what
# it is about, as a file, which is another one from week to week: the loop tells a person of a reason once.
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

# last_change RANGE: print the newest commit of RANGE that changed the folder.
last_change() {
  git -C "$d" log -1 --first-parent --format=%H "$1" -- "$path"
}

# aged: print the commits that the pin can move to without a person, the newest first: for each of the last seven that
# the record shows on the upstream's default branch WAIT_DAYS or more days ago, the last one that changed the folder.
# Seven nights is the time between two runs. One that is gone from the branch's history does not count, nor does one
# that lacks the pinned commit, which came in later from a side branch.
aged() {
  awk -v repo="$repo" -v cutoff="$cutoff" '
    $2 == repo && $1 <= cutoff { sha[++n] = $3 }
    END { for (; n > 0; n--) print sha[n] }
  ' "$work/seen" | {
    n=0
    while [ "$n" -lt 7 ] && read -r c; do
      if in_history "$c" && in_history "$old" "$c"; then
        n=$((n + 1))
        last_change "$old..$c"
      fi
    done
  } | awk '!seen[$0]++'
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
  {
    sh "$here/check-names.sh" --list "$d/$path"
    # The hosts in the other files, which nothing looks up: only whether they go again counts (taken_back).
    git -C "$d" grep -hoiIE 'https?://[a-z0-9.-]+\.[a-z][a-z]+' "$1" -- "$path" ':(exclude,icase)*.md' |
      sed 's|^[^:]*://|host |' | tr '[:upper:]' '[:lower:]'
  } | LC_ALL=C sort -u >"$work/names-$1"
  sed -n 's/^[[:space:]]*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$d/$path/.claude-plugin/plugin.json" \
    2>/dev/null | head -n 1 >"$work/version-$1"
}

# The checks: each prints the reasons that the pin must not move, one a line, and nothing when there is none.

# taken_back: what the upstream's newest commit takes back of the change from the pinned commit to the new one. An
# upstream at work rewrites and deletes lines every day, so a line counts only in the text that Claude Code itself puts
# before the model. Elsewhere it takes a whole file, a commit that says so, or a name that is gone again.
taken_back() {
  {
    taken_back_files | head -n 5
    taken_back_commits | head -n 5
    taken_back_lines | head -n 5
  } | sed 's/^/its upstream has since taken back part of the change	/'
  LC_ALL=C comm -23 "$work/names-$new" "$work/names-$old" | LC_ALL=C comm -23 - "$work/names-$tip" |
    sed 's/^/its upstream has since dropped a name that the change brought in	/'
}

# taken_back_files: the files that are back to what they held before a part of the change, and those that it added and
# that are gone, not moved.
taken_back_files() {
  {
    git -C "$d" log --first-parent --raw --no-abbrev --no-renames --format= "$old..$new" -- "$path"
    echo since
    git -C "$d" diff --raw --no-abbrev --no-renames "$new" "$tip" -- "$path"
    echo moved
    git -C "$d" diff --name-status -M --diff-filter=R "$new" "$tip" -- "$path"
  } | LC_ALL=C awk -F '\t' '
    $0 == "since" || $0 == "moved" { part = $0; next }
    part == "moved" { moved[$2] = 1; next }
    # A line of --raw begins with `:MODE MODE BLOB-BEFORE BLOB-AFTER`; zeros stand for no file.
    { split($1, raw, " ") }
    part == "" { before[$2, raw[3]] = 1; next }
    ($2, raw[4]) in before { back[$2] = raw[4] }
    END { for (f in back) if (back[f] ~ /[^0]/ || !(f in moved)) print "the file " f }
  ' | LC_ALL=C sort
}

# taken_back_commits: the commits since that say that they revert one of the change, by its title or by its hash, or that
# something malicious came in.
taken_back_commits() {
  {
    git -C "$d" log --format='%H %s' "$old..$new" -- "$path"
    # The merges that brought them in, which the log above leaves out.
    git -C "$d" log --first-parent --merges --format='%H %s' "$old..$new" -- "$path"
    echo since
    git -C "$d" log --format='%s%n%b' "$new..$tip" -- "$path"
  } | LC_ALL=C awk '
    # GitHub puts the number of the pull request after a title.
    function title(s) { sub(/ \(#[0-9]+\)$/, "", s); return s }
    $0 == "since" { later = 1; next }
    !later { hash[$1] = 1; sub(/^[0-9a-f]+ /, ""); titles[title($0)] = 1; next }
    tolower($0) ~ /malicious|malware|backdoor|trojan|compromised|hijacked/ { print "a commit: " $0; next }
    /^Revert "/ {
      s = title($0); sub(/^Revert "/, "", s); sub(/"$/, "", s)
      if (title(s) in titles) print "a commit: " $0
    }
    match($0, /[Rr]everts? (commits? )?[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]+/) {
      s = substr($0, RSTART, RLENGTH); sub(/^.* /, "", s)
      for (h in hash) if (index(h, s) == 1) { print "a commit: " $0; break }
    }
  '
}

# taken_back_lines: in the skills, commands, agents, and output styles, the lines that the change dropped and that are
# back, and those that it added and that are gone, with nothing or with less in their place. A line that was only
# rewritten since is not taken back.
taken_back_lines() {
  top=$path/
  [ "$path" != . ] || top=
  set -- ":(icase,glob)$top**/SKILL.md" ":(icase,glob)$top**/commands/**/*.md" ":(icase,glob)$top**/agents/**/*.md" \
    ":(icase,glob)$top**/output-styles/**/*.md"
  # A line that both commits hold, as a heading that stands in two files, was neither brought in nor dropped.
  git -C "$d" grep -ahe '' "$old" -- "$@" | LC_ALL=C sort -u >"$work/lines"
  git -C "$d" grep -ahe '' "$new" -- "$@" | LC_ALL=C sort -u | LC_ALL=C comm -12 - "$work/lines" >"$work/both"
  {
    git -C "$d" diff -U0 -a --no-renames --no-ext-diff --no-textconv --no-color "$old" "$new" -- "$@"
    echo since
    git -C "$d" diff -U0 -a --no-renames --no-ext-diff --no-textconv --no-color "$new" "$tip" -- "$@"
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
    END { for (l in back) if (count[0, l] * count[1, l] < 0) print l }
  ' | LC_ALL=C sort | LC_ALL=C comm -23 - "$work/both" | sed 's/^/the line: /'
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

# check_new: run the checks on the new commit. The names are looked up, on the network, when the others let it through.
check_new() {
  if ! has_folder "$new"; then
    echo "its upstream has removed the folder $path"
    return
  fi
  inspect "$new"
  {
    if [ "$new" != "$old" ] && [ -z "$now" ]; then
      taken_back
      more_by_itself
    fi
    if [ "$kind" = trial ]; then trial_hooks; fi
    if [ "$kind" != skill ]; then missing_skills; fi
  } | tee "$work/found"
  if [ ! -s "$work/found" ]; then missing_names; fi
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
  case $now in
    '')
      targets=
      if [ "$mark" != stay ]; then targets=$(aged); fi
      ;;
    *@*)
      # Up to the commit that a person named, at any time; the pin stays where it does not go forward.
      in_history "${now#*@}" || { echo "update-plugins: ${now#*@} is not a commit of $repo" >&2; exit 1; }
      targets=$(last_change "${now#*@}")
      [ -n "$targets" ] || { echo "update-plugins: ${now#*@} is from before the folder $path" >&2; exit 1; }
      if in_history "$targets" "$old"; then mark=stay; else mark=-; fi
      ;;
    *)
      targets=$(last_change "$old..$tip")
      mark=-
      ;;
  esac

  # A commit that holds the same files as the pinned one is not a move, and those before it are behind the pin.
  moves=
  for c in $targets; do
    if git -C "$d" diff --quiet "$old" "$c" -- "$path"; then break; fi
    moves="$moves $c"
  done

  # The pin moves to the first one that the checks let through. When they stop them all, a person reads the newest one.
  # With no move to make, the pinned commit is checked: a name that its text gives can be gone since.
  inspect "$old"
  inspect "$tip"
  refused=
  for new in ${moves:-$old}; do
    check_new >"$work/reasons"
    [ -s "$work/reasons" ] || break
    if [ -z "$refused" ]; then
      refused=$new
      cp "$work/reasons" "$work/refused"
    fi
  done
  if [ -s "$work/reasons" ]; then
    while read -r reason; do hold "$refused" "$reason"; done <"$work/refused"
    [ "$refused" = "$old" ] || echo "update-plugins: $name stays at $old"
    return
  fi
  if [ -n "$refused" ]; then
    echo "update-plugins: $name passes over $refused: $(sed 's/	/: /; q' "$work/refused")"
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
  sed 's/	/: /; s/^/  /' "$work/problems"
  exit 1
fi
