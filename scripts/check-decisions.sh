#!/bin/sh
# Check one decision table (README「決定の表」): a line starting with 判定： comes before the table, every row's tier is
# 不変条件, 振る舞い, or 経緯, a behavior row names one test, and an invariant row names INV-xx and nothing else.
# With `done`, the references must also exist: the test in the repository's tests, the number in AGENTS.md.
# Usage: check-decisions.sh FILE [open|done] [repo-dir]
set -eu
file=$1
state=${2:-open}
case $state in
  open | "done") ;;
  *) echo "check-decisions: state must be open or done, not $state" >&2; exit 2 ;;
esac

# Print the behavior and invariant rows as "tier<TAB>ref" after checking the table's form.
# LC_ALL=C: awk may compare strings by the locale's collation, where distinct CJK words can compare equal.
rows=$(LC_ALL=C awk '
  function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
  function unquote(s) { if (s ~ /^`[^`]*`$/) s = substr(s, 2, length(s) - 2); return s }
  function cells(line,   n) {
    sub(/^[ \t]*\|/, "", line); sub(/\|[ \t]*$/, "", line)
    n = split(line, c, "|")
    for (i = 1; i <= n; i++) c[i] = trim(c[i])
    return n
  }
  /^判定：/ && !table { verdict = 1 }
  /^[ \t]*\|/ {
    if (done) next
    if (!table) {
      n = cells($0)
      tier = 0; ref = 0
      for (i = 1; i <= n; i++) { if (c[i] == "段") tier = i; if (c[i] == "参照") ref = i }
      if (!tier || !ref) next
      table = 1; header = 1; width = n; start = NR
      next
    }
    if (NR == start + 1) next          # separator
    rows++
    cells($0)
    t = c[tier]; r = unquote(c[ref])
    if (t == "経緯") next
    if (t == "振る舞い") {
      if (r == "") { printf "check-decisions: line %d: a 振る舞い row needs a test name\n", NR > "/dev/stderr"; bad = 1 }
      # Two quoted names with a comma between them: the done check would look for one test of that whole text.
      else if (r ~ /`[ \t]*(,|、)[ \t]*`/) { printf "check-decisions: line %d: a 振る舞い row needs one test name, not \"%s\"; use a row per test\n", NR, r > "/dev/stderr"; bad = 1 }
      else printf "behavior\t%s\n", r
    } else if (t == "不変条件") {
      if (r !~ /^INV-[0-9]+$/) { printf "check-decisions: line %d: a 不変条件 row needs INV-xx, not \"%s\"\n", NR, r > "/dev/stderr"; bad = 1 }
      else printf "invariant\t%s\n", r
    } else {
      printf "check-decisions: line %d: the tier must be 不変条件, 振る舞い, or 経緯, not \"%s\"\n", NR, t > "/dev/stderr"; bad = 1
    }
    next
  }
  table { done = 1 }
  END {
    if (!table) { print "check-decisions: no decision table (a table with 段 and 参照 columns)" > "/dev/stderr"; exit 1 }
    if (!verdict) { print "check-decisions: no line starting with 判定： before the table" > "/dev/stderr"; bad = 1 }
    exit bad
  }
' "$file") || { echo "check-decisions: $file fails" >&2; exit 1; }

[ "$state" = "done" ] || exit 0
[ -n "$rows" ] || exit 0

root=$(cd "${3:-.}" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/harness-lib.sh
. "$here/harness-lib.sh"
tests_pat=$(conf tests 'test/* tests/*')

# The text of every test file, with backslashes removed so an escaped name matches its plain form.
corpus=$(mktemp "${TMPDIR:-/tmp}/uskn-decisions.XXXXXX")
trap 'rm -f "$corpus"' EXIT INT TERM
# A hook's environment names the hook's repository (GIT_DIR and its relatives); drop it, so git looks at $root.
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
git -C "$root" -c core.quotePath=false ls-files --cached --others --exclude-standard | while IFS= read -r path; do
  if matches "$path" "$tests_pat" && [ -f "$root/$path" ]; then
    sed 's/\\//g' "$root/$path"
  fi
done >"$corpus"

status=0
tab=$(printf '\t')
while IFS="$tab" read -r kind ref; do
  case $kind in
    behavior)
      grep -qF -- "$ref" "$corpus" || { echo "check-decisions: $file: no test named \"$ref\""; status=1; }
      ;;
    invariant)
      grep -q "^- $ref:" "$root/AGENTS.md" 2>/dev/null || { echo "check-decisions: $file: $ref is not in AGENTS.md"; status=1; }
      ;;
  esac
done <<ROWS
$rows
ROWS
exit "$status"
