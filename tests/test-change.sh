#!/bin/sh
# The check that a change's tests catch the change (README「テストが変更を捕まえていることの確認」).
# The tests write small shell scripts, so `$` inside single quotes is meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
# shellcheck source=tests/repo-lib.sh
. "$(dirname "$0")/repo-lib.sh"

caught_change_is_clean() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  commit "$d" "テストを書く（赤）"
  calc "$d" 2
  commit "$d" "実装する"
  run_check "$d"
  no_findings "$d"
}

code_without_test() {
  d=$(scratch)/r
  conf_repo "$d"
  calc "$d" 2
  commit "$d" "コードだけを変える"
  run_check "$d"
  has "$d" "finding no-test"
}

added_test_passes_before() {
  d=$(scratch)/r
  conf_repo "$d"
  printf '%s\n' 'test "$(sh src/calc.sh)" = 1' >"$d/tests/test-extra.sh"
  commit "$d" "テストを足す"
  echo 'echo other' >"$d/src/other.sh"
  commit "$d" "コードを足す"
  run_check "$d"
  has "$d" "finding passes-before: tests/test-extra.sh"
}

added_test_fails_after() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 3
  commit "$d" "テストを書く（赤）"
  calc "$d" 2
  commit "$d" "実装する"
  run_check "$d"
  has "$d" "finding fails-after: tests/test-calc.sh"
}

new_file_is_weak_evidence() {
  d=$(scratch)/r
  conf_repo "$d"
  printf '%s\n' 'test "$(sh src/new.sh)" = new' >"$d/tests/test-new.sh"
  commit "$d" "新しいファイルのテストを書く（赤）"
  echo 'echo new' >"$d/src/new.sh"
  commit "$d" "新しいファイルを足す"
  run_check "$d"
  no_findings "$d"
  has "$d" "note weak-evidence: tests/test-new.sh"
}

exempt_with_valid_kind() {
  d=$(scratch)/r
  conf_repo "$d"
  printf '%s\n' 'echo 1 # same' >"$d/src/calc.sh"
  commit "$d" "書き方を整える" "Test-Exempt: refactor: 振る舞いを変えない"
  run_check "$d"
  no_findings "$d"
}

exempt_with_unknown_kind() {
  d=$(scratch)/r
  conf_repo "$d"
  printf '%s\n' 'echo 1 # same' >"$d/src/calc.sh"
  commit "$d" "書き方を整える" "Test-Exempt: cleanup: 振る舞いを変えない"
  run_check "$d"
  has "$d" "finding bad-exempt"
}

documents_only() {
  d=$(scratch)/r
  conf_repo "$d"
  echo 'more' >>"$d/README.md"
  commit "$d" "文書を直す"
  run_check "$d"
  no_findings "$d"
}

checker_change_noted() {
  d=$(scratch)/r
  conf_repo "$d"
  echo '# comment' >>"$d/harness.conf"
  commit "$d" "設定に注釈を足す" "Test-Exempt: config: 注釈だけ"
  run_check "$d"
  has "$d" "note checker-changed: harness.conf"
}

# A repository whose settings say nothing about the mode, with a change that has a finding.
default_mode_is_report() {
  d=$(scratch)/r
  new_repo "$d" "base_branch = main" "tests = tests/*" "test_command = sh"
  git -C "$d" checkout -q -b feature
  calc "$d" 2
  commit "$d" "コードだけを変える"
  run_check "$d"
  has "$d" "finding no-test"
  grep -q 'mode report' "$d.out"
  test "$(cat "$d.status")" = 0
}

report_passes_with_findings() {
  d=$(scratch)/r
  conf_repo "$d"
  calc "$d" 2
  commit "$d" "コードだけを変える"
  run_check "$d"
  has "$d" "finding no-test"
  test "$(cat "$d.status")" = 0
}

enforce_fails_on_finding() {
  d=$(scratch)/r
  conf_repo "$d"
  sed 's/^mode = report$/mode = enforce/' "$d/harness.conf" >"$d/harness.conf.new"
  mv "$d/harness.conf.new" "$d/harness.conf"
  commit "$d" "enforce にする" "Test-Exempt: config: 動作の設定"
  git -C "$d" checkout -q main
  git -C "$d" merge -q --ff-only feature
  git -C "$d" checkout -q feature
  calc "$d" 2
  commit "$d" "コードだけを変える"
  run_check "$d"
  has "$d" "finding no-test"
  test "$(cat "$d.status")" = 1
}

enforce_passes_with_notes_only() {
  d=$(scratch)/r
  conf_repo "$d"
  sed 's/^mode = report$/mode = enforce/' "$d/harness.conf" >"$d/harness.conf.new"
  mv "$d/harness.conf.new" "$d/harness.conf"
  commit "$d" "enforce にする" "Test-Exempt: config: 動作の設定"
  git -C "$d" checkout -q main
  git -C "$d" merge -q --ff-only feature
  git -C "$d" checkout -q feature
  expect "$d" 2
  calc "$d" 2
  commit "$d" "テストとコードを一度に変える"
  run_check "$d"
  no_findings "$d"
  has "$d" "note no-red-commit"
  test "$(cat "$d.status")" = 0
}

# Print a checksum of every tracked file, and the status of the working tree.
tracked_state() {
  (cd "$1" && git ls-files | while read -r f; do cksum "$f"; done && git status --porcelain)
}

leaves_tracked_files() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  commit "$d" "テストを書く（赤）"
  calc "$d" 3
  printf '%s\n' 'case "$(sh src/calc.sh)" in 2|3) ;; *) exit 1 ;; esac' >"$d/tests/test-calc.sh"
  commit "$d" "実装し、テストを緩める"
  before=$(tracked_state "$d")
  run_check "$d"
  has "$d" "finding fails-after: tests/test-calc.sh"
  test "$(tracked_state "$d")" = "$before"
}

ignores_uncommitted() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  commit "$d" "テストを書く（赤）"
  calc "$d" 2
  commit "$d" "実装する"
  calc "$d" 9
  echo 'echo stray' >"$d/src/stray.sh"
  run_check "$d"
  no_findings "$d"
  test "$(cat "$d/src/calc.sh")" = "echo 9"
}

# The test records whether it ran inside a git work tree, in a file outside both trees.
git_tests_run_in_both_trees() {
  d=$(scratch)/r
  mark=$(scratch)/mark
  conf_repo "$d"
  printf '%s\n' "git rev-parse --is-inside-work-tree >>'$mark' 2>&1" \
    'test "$(sh src/calc.sh)" = 2' >"$d/tests/test-calc.sh"
  commit "$d" "gitを使うテストを書く（赤）"
  calc "$d" 2
  commit "$d" "実装する"
  run_check "$d"
  no_findings "$d"
  test "$(cat "$mark")" = "$(printf 'true\ntrue')"
}

on_integration_branch_uses_remote_tip() {
  remote=$(scratch)/remote.git
  git init -q --bare "$remote"
  d=$(scratch)/r
  conf_repo "$d"
  git -C "$d" checkout -q main
  git -C "$d" remote add origin "$remote"
  git -C "$d" push -q origin main
  tip=$(git -C "$d" rev-parse HEAD)
  calc "$d" 2
  commit "$d" "mainの上でコードだけを変える"
  run_check "$d"
  has "$d" "check-change: base $tip"
  has "$d" "finding no-test"
}

defaults_to_main() {
  d=$(scratch)/r
  new_repo "$d" "tests = tests/*" "test_command = sh"
  git -C "$d" checkout -q -b trunk
  calc "$d" 5
  commit "$d" "trunkだけのコミット"
  git -C "$d" checkout -q main
  git -C "$d" checkout -q -b feature
  fork=$(git -C "$d" rev-parse HEAD)
  calc "$d" 2
  commit "$d" "コードだけを変える"
  run_check "$d"
  has "$d" "check-change: base $fork"
}

it "コードとテストを変え、テストが前の木で失敗して後の木で通るとき、確認は指摘を出さない" caught_change_is_clean
it "コードを変えてテストを変えていないとき、確認は指摘を出す" code_without_test
it "足したテストが前の木でも通るとき、確認はそのテストの名前を指摘に出す" added_test_passes_before
it "足したテストが後の木でも失敗するとき、確認はそのテストの名前を指摘に出す" added_test_fails_after
it "新しいファイルへのテストは指摘にならず、弱い証拠として注記に出る" new_file_is_weak_evidence
it "Test-Exempt: の行に6つの種類のどれかと理由があるとき、テストの無い変更は指摘にならない" exempt_with_valid_kind
it "Test-Exempt: の種類が6つのどれでもないとき、確認は指摘を出す" exempt_with_unknown_kind
it "文書だけの変更は、テストと Test-Exempt: の行のどちらが無くても指摘にならない" documents_only
it "確認の仕組みのファイルを変えた変更は、そのことが注記に出る" checker_change_noted
it "動作の設定が無いとき、確認は report で動く" default_mode_is_report
it "report では、指摘があっても検証は成功する" report_passes_with_findings
it "enforce では、指摘が1件でもあれば検証は失敗する" enforce_fails_on_finding
it "enforce でも、注記だけの検証は成功する" enforce_passes_with_notes_only
it "確認とテストの復元は、gitが追跡しているファイルを書き換えない" leaves_tracked_files
it "コミットしていない変更は、確認の対象にならない" ignores_uncommitted
it "gitを使うテストが、前の木と後の木のどちらでも実行できる" git_tests_run_in_both_trees
it "統合先のブランチの上で直接作業しているとき、確認はリモートの先端を基底にする" on_integration_branch_uses_remote_tip
it "統合先のブランチの宣言が無いとき、確認は main を統合先にする" defaults_to_main
finish
