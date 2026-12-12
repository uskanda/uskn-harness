#!/bin/sh
# The parts ledger (README「部品台帳」): every part the harness ships has a row, and every row is complete.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

CHECK="$ROOT/scripts/check-parts.sh"

# copy_repo: print a copy of the folders the ledger check reads; not a git repository.
copy_repo() {
  _d=$(scratch)
  for _p in plugin bin templates tiers scripts tests docs harness.conf; do
    cp -R "$ROOT/$_p" "$_d/$_p"
  done
  echo "$_d"
}

# drop_row DIR PART: remove PART's row from the ledger.
drop_row() {
  grep -qF "| \`$2\` |" "$1/docs/parts.md" || { echo "no row for $2"; return 1; }
  grep -vF "| \`$2\` |" "$1/docs/parts.md" >"$1/parts.tmp"
  mv "$1/parts.tmp" "$1/docs/parts.md"
}

# set_cell DIR PART COLUMN VALUE: replace one cell of PART's row; column 1 is the part.
set_cell() {
  LC_ALL=C awk -F '|' -v part="| \`$2\` |" -v col="$3" -v val="$4" '
    BEGIN { OFS = "|" }
    index($0, part) == 1 { $(col + 1) = " " val " "; hit = 1 }
    { print }
    END { exit !hit }
  ' "$1/docs/parts.md" >"$1/parts.tmp"
  mv "$1/parts.tmp" "$1/docs/parts.md"
}

every_part_has_row() {
  sh "$CHECK" "$ROOT"
  for part in plugin/skills/spec scripts/check-change.sh templates/product "uskn-harness doctor"; do
    d=$(copy_repo)
    sh "$CHECK" "$d"
    drop_row "$d" "$part"
    fails sh "$CHECK" "$d"
  done
  # A skill added without a row.
  d=$(copy_repo)
  mkdir "$d/plugin/skills/extra"
  printf '%s\n' '---' 'name: extra' 'description: An extra skill.' '---' >"$d/plugin/skills/extra/SKILL.md"
  fails sh "$CHECK" "$d"
}

row_complete() {
  for col in 2 3 4; do
    d=$(copy_repo)
    set_cell "$d" plugin/skills/spec "$col" ""
    fails sh "$CHECK" "$d"
  done
  # The owner's mark may be empty or set.
  d=$(copy_repo)
  set_cell "$d" plugin/skills/spec 5 ""
  sh "$CHECK" "$d"
  set_cell "$d" plugin/skills/spec 5 "残す"
  sh "$CHECK" "$d"
}

sensor_exists() {
  d=$(copy_repo)
  set_cell "$d" plugin/skills/spec 3 "test: どこにも無いテストの名前"
  fails sh "$CHECK" "$d"
  # A sensor that is an eval task: only the name's form is checked.
  set_cell "$d" plugin/skills/spec 3 "eval: spec-decision-table"
  sh "$CHECK" "$d"
  set_cell "$d" plugin/skills/spec 3 "eval: Spec Table"
  fails sh "$CHECK" "$d"
  set_cell "$d" plugin/skills/spec 3 "たぶん効いている"
  fails sh "$CHECK" "$d"
}

it "配るスキル、検査、ひな形、コマンドのどれもが、台帳に行を持つ" every_part_has_row
it "台帳の行が、仮説、センサー、退役の条件のどれかを欠くとき、検査が失敗する" row_complete
it "台帳のセンサーの指すテストが実在しないとき、検査が失敗する" sensor_exists
finish
