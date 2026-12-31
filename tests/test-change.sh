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

# review_hint DIR: the lines of the last check that ask for a review.
review_hint() {
  grep '/code-review' "$1.out" || :
}

clean_code_change_asks_for_review() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  commit "$d" "テストを書く（赤）"
  calc "$d" 2
  commit "$d" "実装する"
  run_check "$d"
  test "$(review_hint "$d" | wc -l)" -eq 1
  # It names what to review: without a target, a review of a pushed branch reads nothing.
  review_hint "$d" | grep -qF "/code-review medium $(git -C "$d" rev-parse --short main)...HEAD"
  # It is the last line, and a hint: the outcomes log has no kind for it.
  test "$(tail -n 1 "$d.out")" = "$(review_hint "$d")"
  no_findings "$d"
}

no_review_hint_otherwise() {
  d=$(scratch)/r
  conf_repo "$d"
  echo 'more' >>"$d/README.md"
  commit "$d" "文書を直す"
  run_check "$d"
  test -z "$(review_hint "$d")"
  # A finding comes first: the review waits until the change is clean.
  calc "$d" 2
  commit "$d" "コードだけを変える"
  run_check "$d"
  has "$d" "finding no-test"
  test -z "$(review_hint "$d")"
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

# merged_repo DIR: a change with a red commit and its code, made before the integration branch moved on. The caller
# then commits on `main` and calls merge_main.
merged_repo() {
  conf_repo "$1"
  printf '%s\n' 'test "$(sh src/new.sh)" = new' >"$1/tests/test-new.sh"
  commit "$1" "新しいファイルのテストを書く（赤）"
  echo 'echo new' >"$1/src/new.sh"
  commit "$1" "新しいファイルを足す"
  git -C "$1" checkout -q main
}

# merge_main DIR: merge `main` into the change, as GitHub's "Update branch" does.
merge_main() {
  git -C "$1" checkout -q feature
  git -C "$1" merge -q --no-edit main
}

merged_base_tests_are_left_alone() {
  # The integration branch changed a test with its code: the test as the change's red commit had it fails now.
  d=$(scratch)/r
  merged_repo "$d"
  calc "$d" 2
  expect "$d" 2
  commit "$d" "統合先で、コードとテストを変える"
  merge_main "$d"
  run_check "$d"
  no_findings "$d"
  # The integration branch changed a test alone: the test as the red commit had it passes on both trees.
  e=$(scratch)/r
  merged_repo "$e"
  printf '%s\n' '# 計算の結果を確かめる' 'test "$(sh src/calc.sh)" = 1' >"$e/tests/test-calc.sh"
  commit "$e" "統合先で、テストだけを変える"
  merge_main "$e"
  run_check "$e"
  no_findings "$e"
}

merged_base_amend_is_not_noted() {
  d=$(scratch)/r
  merged_repo "$d"
  printf '%s\n' 'test -f README.md' >"$d/tests/test-readme.sh"
  commit "$d" "統合先で、テストを直す" "Test-Amend: 統合先での直し"
  merge_main "$d"
  run_check "$d"
  no_findings "$d"
  if grep -q '^note test-amend' "$d.out"; then
    echo "a Test-Amend of the integration branch was taken for the change's"
    return 1
  fi
}

# The work of the branch went into `main` as one commit, as a squash merge does, and the branch took `main` in and
# goes on. Its old commits are still the change's, the old red commit among them, and `main` holds the test as that
# commit left it.
squashed_branch_goes_on() {
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  commit "$d" "テストを書く（赤）"
  calc "$d" 2
  commit "$d" "実装する"
  git -C "$d" checkout -q main
  git -C "$d" merge -q --squash feature
  commit "$d" "変更を1つにまとめて入れる"
  merge_main "$d"
  expect "$d" 3
  commit "$d" "続きのテストを書く"
  calc "$d" 3
  commit "$d" "続きを実装する"
  run_check "$d"
  no_findings "$d"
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

code_change_with_test_removed() {
  d=$(scratch)/r
  conf_repo "$d"
  calc "$d" 2
  rm "$d/tests/test-calc.sh"
  commit "$d" "コードを変え、落ちるテストを消す"
  run_check "$d"
  has "$d" "finding no-test"
  # Removing a test alone needs an exemption as well.
  e=$(scratch)/r
  conf_repo "$e"
  rm "$e/tests/test-calc.sh"
  commit "$e" "テストを消す"
  run_check "$e"
  has "$e" "finding no-test"
  git -C "$e" commit -q --amend --no-verify -m "テストを消す" -m "Test-Exempt: removal: 対象の機能を消した"
  run_check "$e"
  no_findings "$e"
}

# Paths that git would quote: Japanese letters and spaces.
unusual_paths() {
  d=$(scratch)/r
  conf_repo "$d"
  mkdir "$d/docs"
  echo '設計' >"$d/docs/設計.md"
  commit "$d" "文書を足す"
  run_check "$d"
  no_findings "$d"
  has "$d" "check-change: documents only"
  # A test whose name has a space and Japanese letters is run, and restored to the red commit's version.
  printf '%s\n' 'test "$(sh src/calc.sh)" = 2' >"$d/tests/test 計算.sh"
  commit "$d" "テストを書く（赤）"
  calc "$d" 3
  printf '%s\n' 'true' >"$d/tests/test 計算.sh"
  commit "$d" "実装し、テストを緩める"
  run_check "$d"
  has "$d" "finding fails-after: tests/test 計算.sh"
}

# A clone that never fetched the integration branch has nothing to compare with.
no_base_repo() {
  new_repo "$1" "base_branch = trunk" "mode = $2" "tests = tests/*" "docs = *.md" "test_command = sh"
  git -C "$1" checkout -q -b feature
  calc "$1" 2
  commit "$1" "コードだけを変える"
}

no_base_fails_in_enforce() {
  d=$(scratch)/r
  no_base_repo "$d" enforce
  run_check "$d"
  test "$(cat "$d.status")" = 1
  grep -q '^check-change: .*trunk' "$d.out"
  fails sh "$ROOT/scripts/check-invariant-change.sh" "$d" >"$d.inv"
  grep -q '^check-invariant-change: .*trunk' "$d.inv"
}

no_base_is_reported() {
  d=$(scratch)/r
  no_base_repo "$d" report
  run_check "$d"
  test "$(cat "$d.status")" = 0
  grep -q '^check-change: .*nothing was compared' "$d.out"
  sh "$ROOT/scripts/check-invariant-change.sh" "$d" >"$d.inv"
  grep -q '^check-invariant-change: .*nothing was compared' "$d.inv"
  # A repository that has only its integration branch, and no remote yet, has nothing to compare even in enforce.
  e=$(scratch)/r
  new_repo "$e" "base_branch = main" "mode = enforce" "tests = tests/*" "test_command = sh"
  run_check "$e"
  test "$(cat "$e.status")" = 0
  grep -q '^check-change: .*nothing was compared' "$e.out"
}

runs_tests_with_empty_home() {
  d=$(scratch)/r
  mark=$(scratch)/mark
  h=$(scratch)/home
  mkdir "$h"
  echo mine >"$h/person.txt"
  conf_repo "$d"
  printf '%s\n' "ls -A \"\$HOME\" >>'$mark'; echo \"xdg=\${XDG_CONFIG_HOME:-}\" >>'$mark'" \
    'test "$(sh src/calc.sh)" = 2' >"$d/tests/test-calc.sh"
  commit "$d" "HOMEを見るテストを書く（赤）"
  calc "$d" 2
  commit "$d" "実装する"
  HOME="$h" XDG_CONFIG_HOME="$h/.config" run_check "$d"
  no_findings "$d"
  test "$(cat "$mark")" = "$(printf 'xdg=\nxdg=')"
}

# A tool a version manager keeps under the person's home is not found with an empty HOME. `test_path` names where
# it is: the command runs once with the person's HOME, and the folders it prints go to the front of PATH.
tool_repo() {
  d=$(scratch)/r
  h=$(scratch)/home
  mkdir -p "$h/tools/bin"
  printf '%s\n' '#!/bin/sh' 'echo 2' >"$h/tools/bin/uskn-two"
  chmod +x "$h/tools/bin/uskn-two"
  conf_repo "$d"
  [ -z "${1:-}" ] || printf '%s\n' "test_path = $1" >>"$d/harness.conf"
  printf '%s\n' 'test -z "$(ls -A "$HOME")"' 'test "$(sh src/calc.sh)" = "$(uskn-two)"' >"$d/tests/test-calc.sh"
  commit "$d" "ホームの下の道具を使うテストを書く（赤）" "Test-Exempt: config: 設定の追加"
  calc "$d" 2
  commit "$d" "実装する"
}

test_path_finds_tools() {
  tool_repo 'echo "$HOME/tools/bin"'
  HOME="$h" run_check "$d"
  no_findings "$d"
  # Without the setting, the tool is not found.
  tool_repo
  HOME="$h" run_check "$d"
  has "$d" "finding fails-after: tests/test-calc.sh"
}

test_path_failure_stops_the_check() {
  tool_repo 'exit 3'
  HOME="$h" run_check "$d"
  test "$(cat "$d.status")" = 1
  has "$d" "check-change: test_path failed"
  if grep -q '^finding' "$d.out"; then return 1; fi
}

# What a test leaves in its temporary folder goes away with the check.
leaves_no_temp_files() {
  d=$(scratch)/r
  where=$(scratch)/where
  conf_repo "$d"
  printf '%s\n' 't=$(mktemp -d "${TMPDIR:-/tmp}/uskn-test.XXXXXX")' "echo \"\$t\" >>'$where'" \
    'test "$(sh src/calc.sh)" = 2' >"$d/tests/test-calc.sh"
  commit "$d" "一時フォルダーを作るテストを書く（赤）"
  calc "$d" 2
  commit "$d" "実装する"
  run_check "$d"
  no_findings "$d"
  test "$(wc -l <"$where" | tr -d ' ')" = 2
  while IFS= read -r t; do
    test ! -e "$t" || { echo "left behind: $t"; return 1; }
  done <"$where"
}

failing_output_is_shown() {
  d=$(scratch)/r
  conf_repo "$d"
  printf '%s\n' 'echo "期待は3、結果は $(sh src/calc.sh)"' 'test "$(sh src/calc.sh)" = 3' >"$d/tests/test-calc.sh"
  commit "$d" "テストを書く（赤）"
  calc "$d" 2
  commit "$d" "実装する"
  run_check "$d"
  has "$d" "finding fails-after: tests/test-calc.sh"
  grep -q '期待は3、結果は 2' "$d.out"
}

# The files that make the check, in this repository's settings.
guarded_covers_test_machinery() {
  (
    root=$ROOT
    # shellcheck source=scripts/harness-lib.sh
    . "$ROOT/scripts/harness-lib.sh"
    pat="$HARNESS_CONF $(conf guarded '')"
    for f in tests/lib.sh tests/repo-lib.sh tests/json-lib.sh scripts/run-tests.sh .github/workflows/verify.yml \
      scripts/check-change.sh harness.conf Makefile; do
      matches "$f" "$pat" || { echo "not guarded: $f"; exit 1; }
    done
  )
}

# fix_follows DIR KIND: the line after the first `finding KIND` line is a `  fix: ` line; print it.
fix_follows() {
  _fix=$(awk -v k="finding $2" 'index($0, k) == 1 { getline; print; exit }' "$1.out")
  case $_fix in
    '  fix: '?*) printf '%s\n' "$_fix" ;;
    *) echo "no fix line after finding $2: $_fix" >&2; return 1 ;;
  esac
}

# Every finding says what to do next, in a line that can be copied from.
findings_carry_fixes() {
  d=$(scratch)/r
  conf_repo "$d"
  calc "$d" 2
  commit "$d" "コードだけを変える" "Test-Exempt: cleanup: 振る舞いを変えない"
  run_check "$d"
  fix=$(fix_follows "$d" "bad-exempt")
  for k in refactor config generated ui-visual removal spike; do
    case $fix in *"$k"*) ;; *) echo "bad-exempt fix lacks $k: $fix"; exit 1 ;; esac
  done
  case $fix in *'Test-Exempt: <kind>: <reason>'*) ;; *) echo "bad-exempt fix lacks the form: $fix"; exit 1 ;; esac
  fix=$(fix_follows "$d" "no-test")
  case $fix in *'Test-Exempt: <kind>: <reason>'*) ;; *) echo "no-test fix lacks the trailer: $fix"; exit 1 ;; esac
  case $fix in *'git commit'*) ;; *) echo "no-test fix lacks the red commit: $fix"; exit 1 ;; esac
  e=$(scratch)/r
  conf_repo "$e"
  rm "$e/tests/test-calc.sh"
  commit "$e" "テストを消す"
  run_check "$e"
  fix=$(fix_follows "$e" "no-test")
  case $fix in *'Test-Exempt: removal: <reason>'*) ;; *) echo "removal fix lacks the trailer: $fix"; exit 1 ;; esac
  f=$(scratch)/r
  conf_repo "$f"
  printf '%s\n' 'r=$(sh src/calc.sh)' 'echo "結果は $r"' 'test "$r" = 3' >"$f/tests/test-calc.sh"
  commit "$f" "テストを書く（赤）"
  calc "$f" 2
  commit "$f" "実装する"
  run_check "$f"
  fix=$(fix_follows "$f" "fails-after")
  case $fix in *'Test-Amend: <reason>'*) ;; *) echo "fails-after fix lacks Test-Amend: $fix"; exit 1 ;; esac
  # The fix line sits between the finding and the end of the failing output.
  awk '/^finding fails-after/ { getline; if ($0 !~ /^  fix: /) exit 1; getline; if ($0 !~ /^  \| /) exit 1; found = 1 } END { exit !found }' "$f.out"
  g=$(scratch)/r
  conf_repo "$g"
  printf '%s\n' 'test "$(sh src/calc.sh)" = 1' >"$g/tests/test-extra.sh"
  commit "$g" "テストを足す"
  echo 'echo other' >"$g/src/other.sh"
  commit "$g" "コードを足す"
  run_check "$g"
  fix=$(fix_follows "$g" "passes-before")
  case $fix in *base*) ;; *) echo "passes-before fix does not name the base tree: $fix"; exit 1 ;; esac
}

# The guide's table of findings has a row for each kind the check prints, and lists the same exemption kinds.
guide_matches_findings() {
  guide="$ROOT/docs/guide.md"
  kinds=$(sed -n 's/.*finding \([a-z-]*\) ".*/\1/p' "$ROOT/scripts/check-change.sh" | sort -u)
  test -n "$kinds"
  for k in $kinds; do
    grep -q "^| \`$k\` |" "$guide" || { echo "docs/guide.md has no row for $k"; exit 1; }
  done
  exempt=$(sed -n 's/^EXEMPT_KINDS="\(.*\)"$/\1/p' "$ROOT/scripts/check-change.sh")
  test -n "$exempt"
  for k in $exempt; do
    grep "^| \`bad-exempt\` |" "$guide" | grep -q "\`$k\`" || { echo "the bad-exempt row lacks $k"; exit 1; }
  done
}

it "コードとテストを変え、テストが前の木で失敗して後の木で通るとき、確認は指摘を出さない" caught_change_is_clean
it "コードを変えてテストを変えていないとき、確認は指摘を出す" code_without_test
it "足したテストが前の木でも通るとき、確認はそのテストの名前を指摘に出す" added_test_passes_before
it "足したテストが後の木でも失敗するとき、確認はそのテストの名前を指摘に出す" added_test_fails_after
it "新しいファイルへのテストは指摘にならず、弱い証拠として注記に出る" new_file_is_weak_evidence
it "Test-Exempt: の行に6つの種類のどれかと理由があるとき、テストの無い変更は指摘にならない" exempt_with_valid_kind
it "Test-Exempt: の種類が6つのどれでもないとき、確認は指摘を出す" exempt_with_unknown_kind
it "文書だけの変更は、テストと Test-Exempt: の行のどちらが無くても指摘にならない" documents_only
it "コードを変えた変更に指摘が無いとき、確認は最後に、PRの前のレビューの案内を1行出す" clean_code_change_asks_for_review
it "文書だけの変更と、指摘のある変更では、確認はレビューの案内を出さない" no_review_hint_otherwise
it "確認の仕組みのファイルを変えた変更は、そのことが注記に出る" checker_change_noted
it "動作の設定が無いとき、確認は report で動く" default_mode_is_report
it "report では、指摘があっても検証は成功する" report_passes_with_findings
it "enforce では、指摘が1件でもあれば検証は失敗する" enforce_fails_on_finding
it "enforce でも、注記だけの検証は成功する" enforce_passes_with_notes_only
it "統合先のブランチを取り込んだ変更で、確認は、統合先だけが変えたテストを指摘に出さない" merged_base_tests_are_left_alone
it "統合先のブランチを取り込んだ変更で、確認は、統合先のコミットの Test-Amend: を注記に出さない" merged_base_amend_is_not_noted
it "まとめて統合先に入れたブランチで作業を続けたとき、確認は、統合先の持つテストを古い赤のコミットの版に戻さない" squashed_branch_goes_on
it "確認とテストの復元は、gitが追跡しているファイルを書き換えない" leaves_tracked_files
it "コミットしていない変更は、確認の対象にならない" ignores_uncommitted
it "gitを使うテストが、前の木と後の木のどちらでも実行できる" git_tests_run_in_both_trees
it "統合先のブランチの上で直接作業しているとき、確認はリモートの先端を基底にする" on_integration_branch_uses_remote_tip
it "統合先のブランチの宣言が無いとき、確認は main を統合先にする" defaults_to_main
it "コードを変えて既存のテストを消した変更と、テストを消しただけの変更に、確認は指摘を出す" code_change_with_test_removed
it "日本語や空白を含むパスのファイルを、確認は正しく分類し、実行し、復元する" unusual_paths
it "enforce で、統合先のブランチを取得していないcloneでは、確認と Invariant-Change: の行の検査は失敗する" no_base_fails_in_enforce
it "統合先のブランチと比べなかったとき、確認と Invariant-Change: の行の検査は、そのことを1行出す" no_base_is_reported
it "確認は、テストを空の HOME で実行する" runs_tests_with_empty_home
it "test_path のコマンドは人の HOME で1回実行され、出力したフォルダーが、空の HOME で動くテストの PATH の先頭に入る" test_path_finds_tools
it "test_path のコマンドが失敗したとき、確認はテストを実行せずに失敗する" test_path_failure_stops_the_check
it "確認は、テストが作った一時ファイルを残さない" leaves_no_temp_files
it "後の木で失敗したテストの出力の末尾が、指摘に添えられる" failing_output_is_shown
it "このリポジトリの確認の仕組みのファイルの一覧が、テストの共通部品、テストの実行、CIの定義を含む" guarded_covers_test_machinery
it "どの指摘の次の行にも、次にする事を写して使える形で書いた fix: の行が出る" findings_carry_fixes
it "手引きの指摘の表は、確認が出す指摘の種類ごとに行を持ち、Test-Exempt: の種類を同じだけ挙げる" guide_matches_findings
finish
