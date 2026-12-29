#!/bin/sh
# INV-03 and INV-05: the verify convention and the CI that runs it.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

WORKFLOW="$ROOT/.github/workflows/verify.yml"

# Print the prerequisites of `verify`, with $(CHECKS) expanded.
verify_prereqs() {
  awk '
    /^CHECKS[ \t]*:?=/ { sub(/^CHECKS[ \t]*:?=[ \t]*/, ""); checks = $0 }
    /^verify:/ { sub(/^verify:[ \t]*/, ""); prereqs = $0 }
    END { gsub(/\$\(CHECKS\)/, checks, prereqs); print prereqs }
  ' "$ROOT/Makefile" | tr -s ' \t' '\n' | sed '/^$/d'
}

verify_runs_every_check() {
  targets=$(sed -n 's/^\(check-[A-Za-z0-9_-]*\):.*/\1/p' "$ROOT/Makefile")
  test -n "$targets"
  prereqs=$(verify_prereqs)
  for t in $targets; do
    printf '%s\n' "$prereqs" | grep -qx "$t" || { echo "verify does not run $t"; return 1; }
  done
  # `make -n verify` must reach every check without error.
  (cd "$ROOT" && make -n verify >/dev/null)
}

ci_calls_verify() {
  test -f "$WORKFLOW"
  grep -Eq '^[[:space:]]*(- )?run:[[:space:]]*make verify[[:space:]]*$' "$WORKFLOW"
}

# job NAME: print the lines of the job NAME of the CI workflow.
job() {
  awk -v head="  $1:" '
    /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { inside = ($0 == head); next }
    /^[^[:space:]#]/ { inside = 0 }
    inside
  ' "$WORKFLOW"
}

# on_runner JOB PREFIX: the job runs on a runner whose name starts with PREFIX.
on_runner() {
  job "$1" | grep -Eq "^    runs-on:[[:space:]]*$2[a-z0-9.-]*[[:space:]]*\$"
}

# One job for each system: a job waits for a runner of its system, and macOS ones often run short.
ci_on_linux_and_macos() {
  on_runner verify ubuntu-
  on_runner verify-macos macos-
  for j in verify verify-macos; do
    job "$j" | grep -Eq '^[[:space:]]*- run:[[:space:]]*make verify[[:space:]]*$'
  done
}

ci_setup_before_verify() {
  for j in verify verify-macos; do
    setup=$(job "$j" | grep -nE '^[[:space:]]*- run:[[:space:]]*make setup[[:space:]]*$' | cut -d: -f1)
    verify=$(job "$j" | grep -nE '^[[:space:]]*- run:[[:space:]]*make verify[[:space:]]*$' | cut -d: -f1)
    test -n "$setup"
    test -n "$verify"
    test "$setup" -lt "$verify"
  done
}

# named_for_runner JOB: the job's check is named `verify (<runner>)`, the name that the protection of main requires.
named_for_runner() {
  runner=$(job "$1" | sed -n 's/^    runs-on:[[:space:]]*//p')
  test -n "$runner"
  job "$1" | grep -Fxq "    name: verify ($runner)"
}

# A pull request waits for Linux alone. The macOS job is skipped there, which GitHub counts as passed, so it keeps
# the name that the protection of main requires. Every other event that starts the workflow runs both.
pr_runs_linux_alone() {
  grep -Eq '^  pull_request:[[:space:]]*$' "$WORKFLOW"
  awk '/^  push:/ { inside = 1; next } /^  [a-z_]+:/ { inside = 0 } inside' "$WORKFLOW" |
    grep -Eq '^    branches:.*[[ ,]main[],]'
  if job verify | grep -q '^    if:'; then
    echo "the Linux job has a condition"
    return 1
  fi
  job verify-macos | grep -Fxq "    if: github.event_name != 'pull_request'"
  named_for_runner verify
  named_for_runner verify-macos
}

# The sh of macOS (bash 3.2) takes the first byte of a multibyte letter for a part of the variable's name before it
# when the locale is UTF-8, and stops there under `set -u`. It does the same for a dollar sign with no name; a
# positional parameter, as in "$1", is read rightly.
# The macOS runner has such a locale, a pull request runs on Linux alone, and dash reads the name rightly: so the
# files are searched, which fails on every system. Where such a letter follows, the name is written with braces,
# and a dollar sign meant as a letter with a backslash.
no_variable_before_multibyte() {
  # The pattern is meant as written.
  # shellcheck disable=SC2016
  found=$(cd "$ROOT" && LC_ALL=C grep -n -E '\$([A-Za-z_][A-Za-z0-9_]*)?[^[:print:][:space:]]' \
    scripts/*.sh tests/*.sh bin/uskn-harness .githooks/pre-push templates/*/.githooks/pre-push || true)
  if [ -n "$found" ]; then
    echo "a multibyte letter follows a variable's name or a dollar sign; write the name with braces:"
    echo "$found"
    return 1
  fi
}

# The usual test run gives each file a temporary folder and removes it, with whatever the file left there.
run_leaves_no_temp_files() {
  d=$(scratch)
  mkdir "$d/tests"
  # shellcheck disable=SC2016
  printf '%s\n' 't=$(mktemp -d "${TMPDIR:-/tmp}/uskn-test.XXXXXX")' 'echo x >"$t/file"' "echo \"\$t\" >'$d/where'" \
    "echo \"\$HOME\" >'$d/home'" >"$d/tests/test-x.sh"
  sh "$ROOT/scripts/run-tests.sh" "$d/tests"
  test -n "$(cat "$d/where")"
  test ! -e "$(cat "$d/where")"
  test ! -e "$(cat "$d/home")"
}


# fake_tests DIR: two test files in DIR/tests printing what tests/lib.sh prints; one case of the second fails
# when FAKE_FAIL is set.
fake_tests() {
  mkdir -p "$1/tests"
  printf '%s\n' "echo 'ok   一つ目'" "echo 'ok   二つ目'" >"$1/tests/test-a.sh"
  # shellcheck disable=SC2016
  printf '%s\n' 'if [ -n "${FAKE_FAIL:-}" ]; then' "  echo 'FAIL 三つ目'; echo '     期待は3、結果は2'; exit 1" 'fi' \
    "echo 'ok   三つ目'" >"$1/tests/test-b.sh"
}

# When every test passes, the run prints one line with the count; each passing case is not listed.
quiet_when_passing() {
  d=$(scratch)
  fake_tests "$d"
  (unset CI USKN_TEST_VERBOSE; sh "$ROOT/scripts/run-tests.sh" "$d/tests") >"$d/out"
  test "$(wc -l <"$d/out" | tr -d ' ')" = 1
  grep -q '3 passed' "$d/out"
}

# A failing run prints the failing case and its log in full, and the count; passing cases stay out.
failures_in_full() {
  d=$(scratch)
  fake_tests "$d"
  if (unset CI USKN_TEST_VERBOSE; FAKE_FAIL=1 sh "$ROOT/scripts/run-tests.sh" "$d/tests") >"$d/out"; then
    echo "the run passed"; exit 1
  fi
  grep -qx 'FAIL 三つ目' "$d/out"
  grep -qx '     期待は3、結果は2' "$d/out"
  grep -q 'test-b.sh' "$d/out"
  grep -q '2 passed, 1 failed' "$d/out"
  fails grep -q '^ok ' "$d/out"
}

# USKN_TEST_VERBOSE=1 lists every case, as CI does.
verbose_lists_every_case() {
  d=$(scratch)
  fake_tests "$d"
  (unset CI; USKN_TEST_VERBOSE=1 sh "$ROOT/scripts/run-tests.sh" "$d/tests") >"$d/out"
  test "$(grep -c '^ok ' "$d/out")" = 3
  (unset USKN_TEST_VERBOSE; CI=true sh "$ROOT/scripts/run-tests.sh" "$d/tests") >"$d/out"
  test "$(grep -c '^ok ' "$d/out")" = 3
}

it "INV-03：make verify が、すべての検査のターゲットを実行する" verify_runs_every_check
it "INV-03：CIの設定が make verify を呼ぶ" ci_calls_verify
it "INV-05：CIが、LinuxとmacOSの両方で検証規約を実行する" ci_on_linux_and_macos
it "INV-05：CIが、make setup で道具を入れる" ci_setup_before_verify
it "CIは、PRではLinuxだけで検証規約を実行し、macOSではmainへのpushの後に実行する" pr_runs_linux_alone
it "シェルのスクリプトは、変数の名前のすぐ後ろに、ASCIIでない文字を書かない" no_variable_before_multibyte
it "テストの実行は、テストが作った一時ファイルを残さない" run_leaves_no_temp_files
it "テストがすべて通ったとき、テストの実行は件数の1行だけを出す" quiet_when_passing
it "テストが失敗したとき、テストの実行は失敗したテストの名前とログを全文で出し、通ったテストは出さない" failures_in_full
it "USKN_TEST_VERBOSE=1 かCIでは、テストの実行は通ったテストも1件ずつ出す" verbose_lists_every_case
finish
