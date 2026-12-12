#!/bin/sh
# The decision table, the planning folders, and the /spec and /ok skills.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# plan_repo DIR: a repository with an AGENTS.md holding INV-01, a test named 足し算が合う, and an empty plans/.
# As in most repositories, the file that sorts last is not a test.
plan_repo() {
  git init -q "$1"
  mkdir -p "$1/tests" "$1/plans/done"
  printf '%s\n' '## Hard constraints' '- INV-01: rule.' '## Tests' >"$1/AGENTS.md"
  printf '%s\n' 'it "足し算が合う" add' >"$1/tests/test-calc.sh"
  echo 'x 1.0' >"$1/versions.txt"
}

# write_table FILE VERDICT ROW...: a decision table preceded by VERDICT (no verdict line when it is empty).
write_table() {
  _file=$1
  _verdict=$2
  shift 2
  mkdir -p "$(dirname "$_file")"
  {
    echo "# 計画"
    echo
    [ -n "$_verdict" ] && { echo "$_verdict"; echo; }
    echo "| 番号 | 決定 | 推奨 | 段 | 参照 |"
    echo "|---|---|---|---|---|"
    printf '%s\n' "$@"
  } >"$_file"
}

VERDICT="判定：小さな変更。決定が2つで、戻せない影響が無い"

check_table() {
  sh "$ROOT/scripts/check-decisions.sh" "$@"
}

check_plans() {
  sh "$ROOT/scripts/check-plans.sh" "$1"
}

verdict_required() {
  d=$(scratch)
  write_table "$d/t.md" "$VERDICT" "| Q1 | 置き場 | A | 経緯 |  |"
  check_table "$d/t.md"
  write_table "$d/t.md" "" "| Q1 | 置き場 | A | 経緯 |  |"
  fails check_table "$d/t.md"
  write_table "$d/t.md" "判定 小さな変更" "| Q1 | 置き場 | A | 経緯 |  |"
  fails check_table "$d/t.md"
}

tier_closed() {
  d=$(scratch)
  write_table "$d/t.md" "$VERDICT" "| Q1 | 置き場 | A | 方針 |  |"
  fails check_table "$d/t.md"
  write_table "$d/t.md" "$VERDICT" "| Q1 | 置き場 | A | 経緯 |  |" "| Q2 | 名前 | B |  |  |"
  fails check_table "$d/t.md"
}

history_needs_no_ref() {
  d=$(scratch)
  write_table "$d/t.md" "$VERDICT" "| Q1 | 置き場 | A | 経緯 |  |" "| Q2 | 名前 | B | 経緯 | |"
  check_table "$d/t.md"
}

behavior_needs_ref() {
  d=$(scratch)
  write_table "$d/t.md" "$VERDICT" "| Q1 | 置き場 | A | 振る舞い | 足し算が合う |"
  check_table "$d/t.md"
  write_table "$d/t.md" "$VERDICT" "| Q1 | 置き場 | A | 振る舞い |  |"
  fails check_table "$d/t.md"
}

invariant_ref_form() {
  d=$(scratch)
  write_table "$d/t.md" "$VERDICT" "| Q1 | 置き場 | A | 不変条件 | INV-01 |"
  check_table "$d/t.md"
  write_table "$d/t.md" "$VERDICT" "| Q1 | 置き場 | A | 不変条件 | 足し算が合う |"
  fails check_table "$d/t.md"
  write_table "$d/t.md" "$VERDICT" "| Q1 | 置き場 | A | 不変条件 |  |"
  fails check_table "$d/t.md"
}

done_behavior_test_exists() {
  d=$(scratch)
  plan_repo "$d"
  write_table "$d/plans/done/a/decisions.md" "$VERDICT" "| Q1 | 置き場 | A | 振る舞い | 足し算が合う |"
  check_plans "$d"
  write_table "$d/plans/done/a/decisions.md" "$VERDICT" "| Q1 | 置き場 | A | 振る舞い | 引き算が合う |"
  fails check_plans "$d"
}

done_invariant_exists() {
  d=$(scratch)
  plan_repo "$d"
  write_table "$d/plans/done/a/decisions.md" "$VERDICT" "| Q1 | 置き場 | A | 不変条件 | INV-01 |"
  check_plans "$d"
  write_table "$d/plans/done/a/decisions.md" "$VERDICT" "| Q1 | 置き場 | A | 不変条件 | INV-02 |"
  fails check_plans "$d"
}

done_passes_whatever_sorts_last() {
  d=$(scratch)
  plan_repo "$d"
  test "$(git -C "$d" ls-files --cached --others --exclude-standard | tail -n 1)" = versions.txt
  write_table "$d/plans/done/a/decisions.md" "$VERDICT" \
    "| Q1 | 置き場 | A | 振る舞い | 足し算が合う |" "| Q2 | 名前 | B | 不変条件 | INV-01 |"
  check_plans "$d" >"$d.out" 2>&1 || { cat "$d.out"; echo "check-plans failed"; return 1; }
  # A failure names its reason.
  write_table "$d/plans/done/a/decisions.md" "$VERDICT" "| Q1 | 置き場 | A | 振る舞い | 引き算が合う |"
  fails check_plans "$d" >"$d.out" 2>&1
  grep -q '引き算が合う' "$d.out"
}

open_plan_needs_no_test() {
  d=$(scratch)
  plan_repo "$d"
  write_table "$d/plans/a/decisions.md" "$VERDICT" \
    "| Q1 | 置き場 | A | 振る舞い | 引き算が合う |" "| Q2 | 名前 | B | 不変条件 | INV-02 |"
  check_plans "$d"
}

plan_folder_needs_table() {
  d=$(scratch)
  plan_repo "$d"
  check_plans "$d"
  mkdir -p "$d/plans/a"
  echo "覚え書き" >"$d/plans/a/notes.md"
  fails check_plans "$d"
  rm -r "$d/plans/a"
  mkdir -p "$d/plans/done/b"
  echo "覚え書き" >"$d/plans/done/b/notes.md"
  fails check_plans "$d"
}

own_convention_skips() {
  d=$(scratch)
  plan_repo "$d"
  mkdir -p "$d/plans/a" "$d/plans/done/b"
  write_table "$d/plans/done/b/decisions.md" "" "| Q1 | 置き場 | A | 方針 |  |"
  echo "Planning convention: OpenSpec" >>"$d/AGENTS.md"
  check_plans "$d"
}

# frontmatter FILE KEY: print the value of KEY in the YAML front matter of FILE.
frontmatter() {
  awk -v k="$2" '
    NR == 1 { if ($0 != "---") exit; next }
    $0 == "---" { exit }
    index($0, k ":") == 1 { v = substr($0, length(k) + 2); gsub(/^[ \t]+|[ \t]+$/, "", v); print v; exit }
  ' "$1"
}

ok_not_model_invocable() {
  test "$(frontmatter "$ROOT/plugin/skills/ok/SKILL.md" disable-model-invocation)" = true
}

skills_exist() {
  for s in spec ok; do
    f="$ROOT/plugin/skills/$s/SKILL.md"
    test -f "$f"
    test "$(frontmatter "$f" name)" = "$s"
    test -n "$(frontmatter "$f" description)"
    test "$(wc -l <"$f")" -le 500
  done
}

# macOS awk compares strings with strcoll, and the en_US.UTF-8 collation gives CJK letters no weight (issue #35).
locale_independent() {
  d=$(scratch)
  write_table "$d/t.md" "$VERDICT" "| Q1 | 置き場 | A | 不変条件 | INV-01 |" "| Q2 | 名前 | B | 経緯 |  |"
  LC_ALL=en_US.UTF-8 sh "$ROOT/scripts/check-decisions.sh" "$d/t.md"
  write_table "$d/t.md" "$VERDICT" "| Q1 | 置き場 | A | 方針 |  |"
  fails env LC_ALL=en_US.UTF-8 sh "$ROOT/scripts/check-decisions.sh" "$d/t.md"
}

# The table the skill shows is what the agent copies, so it holds a row of every tier and passes the check.
skill_sample_passes() {
  d=$(scratch)
  awk '/^```markdown$/ { on = 1; next } /^```$/ { on = 0 } on' "$ROOT/plugin/skills/spec/SKILL.md" >"$d/t.md"
  grep -q '| 不変条件 | INV-[0-9][0-9]* |$' "$d/t.md"
  grep -q '| 振る舞い |' "$d/t.md"
  grep -q '| 経緯 |' "$d/t.md"
  check_table "$d/t.md"
}

# Two names in one cell pass while the plan is open and can never match a test once it is done.
# shellcheck disable=SC2016
one_ref_per_row() {
  d=$(scratch)
  write_table "$d/t.md" "$VERDICT" '| Q1 | 置き場 | A | 振る舞い | `足し算が合う`, `引き算が合う` |'
  fails check_table "$d/t.md" 2>"$d.err"
  grep -q 'one test name' "$d.err"
  write_table "$d/t.md" "$VERDICT" '| Q1 | 置き場 | A | 振る舞い | `足し算が合う`、`引き算が合う` |'
  fails check_table "$d/t.md"
  write_table "$d/t.md" "$VERDICT" '| Q1 | 置き場 | A | 振る舞い | `足し算が合う` |'
  check_table "$d/t.md"
  # A name may hold a comma.
  write_table "$d/t.md" "$VERDICT" '| Q1 | 置き場 | A | 振る舞い | 足し算が合い, 引き算も合う |'
  check_table "$d/t.md"
}

it "決定の表の前に 判定： で始まる行が無いとき、検査が失敗する" verdict_required
it "段が 不変条件、振る舞い、経緯 のどれでもない行があるとき、検査が失敗する" tier_closed
it "段が 経緯 の行は、参照が空でも合格になる" history_needs_no_ref
it "段が 振る舞い の行の参照が空のとき、検査が失敗する" behavior_needs_ref
it "段が 不変条件 の行の参照が INV-xx の形でないとき、検査が失敗する" invariant_ref_form
it "終わった計画の表で、振る舞い の行の参照するテストが実在しないとき、検査が失敗する" done_behavior_test_exists
it "終わった計画の表で、不変条件 の行の参照する番号が AGENTS.md に無いとき、検査が失敗する" done_invariant_exists
it "終わった計画の検査は、参照が実在すれば、リポジトリの最後のファイルがテストでなくても合格する" done_passes_whatever_sorts_last
it "進行中の計画の表では、参照するテストがまだ無くても合格になる" open_plan_needs_no_test
it "plans/ の直下か plans/done/ の直下の計画のフォルダーに決定の表が無いとき、検査が失敗する" plan_folder_needs_table
it "AGENTS.md に Planning convention: の行があるリポジトリでは、plans/ の検査は何も確かめずに合格する" own_convention_skips
it "/ok のスキルは、モデルからは呼び出せない設定になっている" ok_not_model_invocable
it "/spec のスキルと /ok のスキルがある" skills_exist
it "ロケールが en_US.UTF-8 でも、決定の表の検査は段と参照の列を読み違えない" locale_independent
it "/spec のスキルが見本に示す決定の表は、3つの段の行を持ち、検査を通る" skill_sample_passes
it "段が 振る舞い の行の参照がテストの名前を2つ並べているとき、検査が失敗する" one_ref_per_row
finish
