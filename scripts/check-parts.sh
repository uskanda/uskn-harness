#!/bin/sh
# The parts ledger (README「部品台帳」): every part the harness ships has a row in docs/parts.md, and every row
# has a hypothesis, a sensor, and a retirement condition. The parts are the plugin's skills, the checks a product
# repository can copy, the templates, the settings of the sandbox tiers, and the commands of `uskn-harness`.
# A sensor is `test: <the name of a test>`, which must exist, or `eval: <task-name>`, whose form alone is checked:
# the eval run finds out whether the task exists.
# A trial of the version list (README「お試しの部品」) is a part too, named `<name>@uskn-harness`; its retirement
# condition holds its deadline, `期限 YYYY-MM-DD`, which the daily loop reads (scripts/trials.sh).
# Usage: check-parts.sh [ROOT]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "${1:-.}" && pwd)
# shellcheck source=scripts/harness-lib.sh
. "$here/harness-lib.sh"
ledger=$root/docs/parts.md
[ -f "$ledger" ] || { echo "check-parts: $ledger is missing"; exit 1; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/uskn-parts.XXXXXX")
trap 'rm -rf "$tmp"' EXIT INT TERM
status=0

# The parts that must have a row.
{
  for d in "$root"/plugin/skills/*/ "$root"/templates/*/ "$root"/tiers/*/; do
    [ -d "$d" ] || continue
    d=${d%/}
    echo "${d#"$root"/}"
  done
  # The checks: the files init copies, without the library they share.
  sed -n '/^CHECK_FILES="/,/"$/p' "$root/bin/uskn-harness" | tr -d '"' | sed 's/^CHECK_FILES=//' | tr ' ' '\n' |
    sed '/^$/d; /-lib\.sh$/d; s|^|scripts/|'
  # The commands: the ones the usage names.
  sed -n 's/^  echo "[a-z: ]*uskn-harness \([a-z][a-z]*\).*/uskn-harness \1/p' "$root/bin/uskn-harness" | sort -u
} >"$tmp/parts"

# The rows: part, hypothesis, sensor, retirement condition, owner's mark.
LC_ALL=C awk -F '|' '
  function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
  /^\|/ {
    rows++
    if (rows <= 2) next
    if (NF != 7) { printf "check-parts: line %d needs 5 cells, has %d\n", NR, NF - 2 > "/dev/stderr"; bad = 1; next }
    part = trim($2); gsub(/`/, "", part)
    sensor = trim($4); gsub(/`/, "", sensor)
    if (part == "") { printf "check-parts: line %d names no part\n", NR > "/dev/stderr"; bad = 1; next }
    if (trim($3) == "") { printf "check-parts: %s has no hypothesis\n", part > "/dev/stderr"; bad = 1 }
    if (sensor == "") { printf "check-parts: %s has no sensor\n", part > "/dev/stderr"; bad = 1 }
    if (trim($5) == "") { printf "check-parts: %s has no retirement condition\n", part > "/dev/stderr"; bad = 1 }
    printf "%s\t%s\n", part, sensor
  }
  END { exit bad }
' "$ledger" >"$tmp/rows" 2>"$tmp/errors" || status=1
cat "$tmp/errors"

tab=$(printf '\t')
while read -r part; do
  grep -q "^$part$tab" "$tmp/rows" || {
    echo "check-parts: $part has no row in docs/parts.md"
    status=1
  }
done <"$tmp/parts"

if [ -f "$root/versions.txt" ]; then
  awk '$1 == "trial" { print $2 }' "$root/versions.txt" >"$tmp/trials"
  while read -r name; do
    row=$(LC_ALL=C grep -F "| \`$name@uskn-harness\` |" "$ledger" || true)
    if [ -z "$row" ]; then
      echo "check-parts: the trial $name has no row \`$name@uskn-harness\` in docs/parts.md"
      status=1
    elif ! printf '%s\n' "$row" | LC_ALL=C awk -F '|' '{ exit !($5 ~ /期限 [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/) }'; then
      echo "check-parts: the retirement condition of the trial $name names no deadline (期限 YYYY-MM-DD)"
      status=1
    fi
  done <"$tmp/trials"
fi

test_names "$root/tests" >"$tmp/names"
while IFS=$tab read -r part sensor; do
  case $sensor in
    '') ;;
    "test: "*)
      grep -qxF -- "${sensor#test: }" "$tmp/names" || {
        echo "check-parts: the sensor of $part names a test that does not exist: ${sensor#test: }"
        status=1
      }
      ;;
    "eval: "*)
      case ${sensor#eval: } in
        '' | *[!a-z0-9-]*)
          echo "check-parts: the sensor of $part must name an eval task in lowercase letters, digits, and hyphens"
          status=1
          ;;
      esac
      ;;
    *)
      echo "check-parts: the sensor of $part must be \`test: <name>\` or \`eval: <task>\`"
      status=1
      ;;
  esac
done <"$tmp/rows"
exit "$status"
