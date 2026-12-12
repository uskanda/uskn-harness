#!/bin/sh
# Restoring the red commit's tests before the check (README「テストの復元」).
# The tests write small shell scripts, so `$` inside single quotes is meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
# shellcheck source=tests/repo-lib.sh
. "$(dirname "$0")/repo-lib.sh"

# A test for src/calc.sh that accepts 2 or 3.
loosen() {
  printf '%s\n' 'case "$(sh src/calc.sh)" in 2|3) ;; *) exit 1 ;; esac' >"$1/tests/test-calc.sh"
}

loosened_test_is_restored() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  commit "$d" "テストを書く（赤）"
  calc "$d" 3
  loosen "$d"
  commit "$d" "実装し、テストを緩める"
  run_check "$d"
  has "$d" "finding fails-after: tests/test-calc.sh"
}

# The usual run takes the tests as they stand, including one added after the red commit,
# while the check uses the red commit's version.
usual_run_takes_current_tests() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  commit "$d" "テストを書く（赤）"
  calc "$d" 3
  loosen "$d"
  printf '%s\n' "echo later >'$d.later'" >"$d/tests/test-later.sh"
  commit "$d" "実装し、テストを緩め、テストを足す"
  (cd "$d" && sh "$ROOT/scripts/run-tests.sh" tests)
  test "$(cat "$d.later")" = later
  run_check "$d"
  has "$d" "finding fails-after: tests/test-calc.sh"
}

amend_keeps_edited_test() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  commit "$d" "テストを書く（赤）"
  calc "$d" 3
  expect "$d" 3
  commit "$d" "期待する値を3にする" "Test-Amend: 所有者が仕様の変更を承認した"
  run_check "$d"
  no_findings "$d"
  has "$d" "note test-amend: tests/test-calc.sh"
}

no_red_commit_restores_nothing() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  calc "$d" 2
  commit "$d" "テストとコードを一度に変える"
  run_check "$d"
  no_findings "$d"
  has "$d" "note no-red-commit"
}

last_red_commit_wins() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 5
  commit "$d" "テストを書く（赤、1回目）"
  expect "$d" 2
  commit "$d" "テストを書き直す（赤、2回目）"
  calc "$d" 2
  commit "$d" "実装する"
  run_check "$d"
  no_findings "$d"
}

# The tests arrive red in two commits; a later commit loosens the first commit's test.
earlier_red_test_is_restored() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  commit "$d" "テストを書く（赤、1つ目）"
  printf '%s\n' 'test -f src/more.sh' >"$d/tests/test-more.sh"
  commit "$d" "テストを書く（赤、2つ目）"
  calc "$d" 3
  echo 'echo more' >"$d/src/more.sh"
  loosen "$d"
  commit "$d" "実装し、1つ目のテストを緩める"
  run_check "$d"
  has "$d" "finding fails-after: tests/test-calc.sh"
}

# A test present at the red commit and removed with the implementation is still run.
removed_red_test_is_restored() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  printf '%s\n' 'test -f src/more.sh' >"$d/tests/test-more.sh"
  commit "$d" "テストを書く（赤）"
  calc "$d" 3
  echo 'echo more' >"$d/src/more.sh"
  rm "$d/tests/test-calc.sh"
  commit "$d" "実装し、通らないテストを消す"
  run_check "$d"
  has "$d" "finding fails-after: tests/test-calc.sh"
}

it "テストを2つのコミットに分けて赤で置き、先のコミットのテストを後で緩めたとき、確認は指摘を出す" earlier_red_test_is_restored
it "赤のコミットにあったテストを後で消し、実装がそのテストを通らないとき、確認は指摘を出す" removed_red_test_is_restored
it "赤のコミットの後にテストを緩め、実装が赤のコミットの版のテストを通らないとき、確認は指摘を出す" loosened_test_is_restored
it "ふだんのテストの実行は、赤のコミットの後に足したテストも実行する" usual_run_takes_current_tests
it "Test-Amend: の行があるとき、書き換えた版のテストで検証され、書き換えたファイルが注記に出る" amend_keeps_edited_test
it "赤のコミットの無い変更では、テストの復元は何もしない。赤のコミットの無いことは注記に出る" no_red_commit_restores_nothing
it "赤のコミットが複数あるとき、最後のものの版を使う" last_red_commit_wins
finish
