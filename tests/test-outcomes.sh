#!/bin/sh
# INV-13: the outcomes log; and the list of behaviors.
# The tests write small shell scripts, so `$` inside single quotes is meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
# shellcheck source=tests/repo-lib.sh
. "$(dirname "$0")/repo-lib.sh"

RECORD="$ROOT/scripts/record-outcome.sh"

record_has_four_fields() {
  log=$(scratch)/outcomes.log
  OUTCOMES_LOG=$log sh "$RECORD" check-change no-test 2
  OUTCOMES_LOG=$log sh "$RECORD" verify verify-pass 1
  awk -F '\t' '
    NF != 4 { bad = 1 }
    $1 !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/ { bad = 1 }
    $2 !~ /^[a-z0-9-]+$/ || $3 !~ /^[a-z0-9-]+$/ || $4 !~ /^[0-9]+$/ { bad = 1 }
    END { exit bad || NR != 2 }
  ' "$log"
  # Prose, paths, and other counts are refused.
  fails env OUTCOMES_LOG="$log" sh "$RECORD" "check change" no-test 1
  fails env OUTCOMES_LOG="$log" sh "$RECORD" scripts/check-change.sh no-test 1
  fails env OUTCOMES_LOG="$log" sh "$RECORD" check-change no-test many
  test "$(wc -l <"$log" | tr -d ' ')" = 2
}

unknown_kind_refused() {
  log=$(scratch)/outcomes.log
  OUTCOMES_LOG=$log sh "$RECORD" check-change fails-after 1
  fails env OUTCOMES_LOG="$log" sh "$RECORD" check-change flaky 1
  fails env OUTCOMES_LOG="$log" sh "$RECORD" check-change "no-test; rm -rf ." 1
  test "$(wc -l <"$log" | tr -d ' ')" = 1
}

log_untracked() {
  git -C "$ROOT" check-ignore -q .harness/outcomes.log
  d=$(scratch)/r
  git init -q "$d"
  (cd "$d" && sh "$RECORD" verify verify-pass 1)
  test -s "$d/.harness/outcomes.log"
}

check_records_counts() {
  d=$(scratch)/r
  conf_repo "$d"
  calc "$d" 2
  commit "$d" "コードだけを変える"
  echo 'echo 3' >"$d/src/more.sh"
  commit "$d" "コードを足す"
  run_check "$d"
  grep -q "	check-change	no-test	1$" "$d.log"
  grep -q "	check-change	no-red-commit	1$" "$d.log"
}

check_records_exempt_kinds() {
  d=$(scratch)/r
  conf_repo "$d"
  printf '%s\n' 'echo 1 # a' >"$d/src/calc.sh"
  commit "$d" "書き方を整える" "Test-Exempt: refactor: 振る舞いを変えない"
  printf '%s\n' 'echo 1 # b' >"$d/src/calc.sh"
  commit "$d" "もう一度整える" "Test-Exempt: refactor: 振る舞いを変えない"
  echo 'x = 1' >"$d/app.conf"
  commit "$d" "設定を足す" "Test-Exempt: config: 既定の値"
  run_check "$d"
  grep -q "	check-change	exempt-refactor	2$" "$d.log"
  grep -q "	check-change	exempt-config	1$" "$d.log"
}

behaviors_list_everything() {
  out=$(cd "$ROOT" && make -s behaviors)
  sed -n 's/^- \(INV-[0-9][0-9]*:.*\)/\1/p' "$ROOT/AGENTS.md" | while IFS= read -r line; do
    printf '%s\n' "$out" | grep -qxF "$line" || { echo "missing: $line"; exit 1; }
  done
  cat "$ROOT"/tests/test-*.sh | sed -n 's/^it "\(.*\)" [a-z_]*$/\1/p' | while IFS= read -r name; do
    printf '%s\n' "$out" | grep -qxF "$name" || { echo "missing: $name"; exit 1; }
  done
}

behaviors_drop_removed() {
  d=$(scratch)
  mkdir -p "$d/tests"
  printf '%s\n' "## Hard constraints" "- INV-01: one." >"$d/AGENTS.md"
  printf '%s\n' 'it "残るテスト" a' >"$d/tests/test-a.sh"
  printf '%s\n' 'it "消すテスト" b' >"$d/tests/test-b.sh"
  sh "$ROOT/scripts/behaviors.sh" "$d/AGENTS.md" "$d/tests" | grep -qx "消すテスト"
  rm "$d/tests/test-b.sh"
  out=$(sh "$ROOT/scripts/behaviors.sh" "$d/AGENTS.md" "$d/tests")
  printf '%s\n' "$out" | grep -qx "残るテスト"
  fails sh -c 'printf "%s\n" "$1" | grep -q "消すテスト"' x "$out"
}

verify_records_result() {
  plan=$(cd "$ROOT" && make -n verify)
  printf '%s\n' "$plan" | grep -q 'record-outcome.sh verify verify-pass 1'
  checks=$(printf '%s\n' "$plan" | grep -c '^sh scripts/check-\|^shellcheck\|^sh scripts/run-tests')
  test "$(printf '%s\n' "$plan" | grep -c 'record-outcome.sh verify verify-fail 1')" -ge "$checks"
}

it "INV-13：結果の記録の行は、時刻、検査の名前、種類、件数だけを持つ" record_has_four_fields
it "INV-13：一覧に無い種類を足そうとすると、記録のコマンドが拒否する" unknown_kind_refused
it "結果の記録の置き場を、gitが追跡しない" log_untracked
it "確認は、指摘と注記の種類ごとの件数を結果の記録に足す" check_records_counts
it "確認は、Test-Exempt: の種類ごとの件数を結果の記録に足す" check_records_exempt_kinds
it "make behaviors が、すべてのテストの名前と不変条件を出力する" behaviors_list_everything
it "make behaviors の出力に、消したテストの名前が残らない" behaviors_drop_removed
it "検証規約は、成功と失敗を結果の記録に足す" verify_records_result
finish
