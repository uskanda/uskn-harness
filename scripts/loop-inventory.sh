#!/bin/sh
# The nightly inventory of the user layer (README「ユーザー層の棚卸し」): `uskn-harness doctor --counts` counts, by
# kind, what came into the user layer by another way than install and is not trusted. When a kind's count grew since
# the last run, print a report for an issue and exit 0; otherwise print nothing and exit 1. The report holds kinds
# and counts alone: the repository is public, so no names, places, or commands (INV-13 keeps the same rule).
# Usage: loop-inventory.sh STATE-DIR      the counts of the last run are kept in STATE-DIR/inventory-counts
set -eu
here=$(cd "$(dirname "$0")" && pwd)
[ $# -eq 1 ] || { echo "usage: loop-inventory.sh STATE-DIR" >&2; exit 2; }
mkdir -p "$1"
last=$1/inventory-counts
now=$(mktemp "${TMPDIR:-/tmp}/uskn-inventory.XXXXXX")
trap 'rm -f "$now"' EXIT INT TERM
if ! sh "$here/../bin/uskn-harness" doctor --counts >"$now"; then
  echo "loop-inventory: uskn-harness doctor --counts failed; the counts of the last run are kept" >&2
  exit 2
fi
[ -f "$last" ] || : >"$last"
# kind, the last count, the count now, and whether it grew.
LC_ALL=C awk '
  FILENAME == ARGV[1] { before[$1] = $2; next }
  { kinds[$1] = 1; now[$1] = $2 }
  END { for (k in before) kinds[k] = 1; for (k in kinds) print k, before[k] + 0, now[k] + 0, (now[k] + 0 > before[k] + 0) }
' "$last" "$now" | LC_ALL=C sort >"$now.table"
cp "$now" "$last"
grew=$(awk '$4 == 1' "$now.table")
if [ -z "$grew" ]; then
  rm -f "$now.table"
  exit 1
fi
echo "ユーザー層に、\`uskn-harness install\` が置かず、信頼の記録にも無い物が、前回の棚卸しより増えた。"
echo
echo "| 種類 | 前回 | 今回 |"
echo "|---|---|---|"
awk '{ printf "| %s | %d | %d |\n", $1, $2, $3 }' "$now.table"
echo
echo "名前と場所は、その端末で \`uskn-harness doctor\` を打つと出る。自分で入れた物は \`uskn-harness trust <名前>\` で記録する。"
rm -f "$now.table"
