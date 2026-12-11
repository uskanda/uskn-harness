#!/bin/sh
# The length of ADRs and the format of the assumptions list.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# Write an ADR with $2 lines of filler and $3 decisions into directory $1.
write_adr() {
  mkdir -p "$1"
  {
    echo "# ADR-0001: x"
    echo
    echo "## 決定"
    echo
    awk -v n="$3" 'BEGIN { for (i = 1; i <= n; i++) printf "%d. 決定%d\n", i, i }'
    echo
    echo "## 結果"
    awk -v n="$2" 'BEGIN { for (i = 1; i <= n; i++) print "- 行" }'
  } >"$1/0001-x.md"
}

adr_limits() {
  sh "$ROOT/scripts/check-adr.sh" "$ROOT/docs/adr"
  d=$(scratch)
  write_adr "$d" 49 5   # 6 + 5 + 49 = 60 lines
  sh "$ROOT/scripts/check-adr.sh" "$d"
  write_adr "$d" 50 5   # 61 lines
  fails sh "$ROOT/scripts/check-adr.sh" "$d"
  write_adr "$d" 10 6
  fails sh "$ROOT/scripts/check-adr.sh" "$d"
}

write_assumptions() {
  {
    echo "# 前提"
    echo
    echo "| 事実 | 確かめた版 | 確かめ方 |"
    echo "|---|---|---|"
    printf '%s\n' "$@"
  } >"$1"
}

assumptions_complete() {
  sh "$ROOT/scripts/check-assumptions.sh" "$ROOT/docs/assumptions.md"
  d=$(scratch)
  write_assumptions "$d/a.md" "| 事実 | 2.1.345 | claude -p で確かめた |"
  sh "$ROOT/scripts/check-assumptions.sh" "$d/a.md"
  write_assumptions "$d/a.md" "|  | 2.1.345 | claude -p で確かめた |"
  fails sh "$ROOT/scripts/check-assumptions.sh" "$d/a.md"
  write_assumptions "$d/a.md" "| 事実 |  | claude -p で確かめた |"
  fails sh "$ROOT/scripts/check-assumptions.sh" "$d/a.md"
  write_assumptions "$d/a.md" "| 事実 | 2.1.345 |"
  fails sh "$ROOT/scripts/check-assumptions.sh" "$d/a.md"
}

it "ADRが61行以上か、決定が6項目以上のとき、検査が失敗する" adr_limits
it "前提の一覧の項目が、事実、確かめた版、確かめ方のどれかを欠くとき、検査が失敗する" assumptions_complete
finish
