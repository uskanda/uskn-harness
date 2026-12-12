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

ci_on_linux_and_macos() {
  grep -Eq 'runs-on:[[:space:]]*\$\{\{[[:space:]]*matrix\.os[[:space:]]*\}\}' "$WORKFLOW"
  os_line=$(grep -E '^[[:space:]]*os:[[:space:]]*\[' "$WORKFLOW")
  printf '%s\n' "$os_line" | grep -q 'ubuntu-'
  printf '%s\n' "$os_line" | grep -q 'macos-'
}

ci_setup_before_verify() {
  setup=$(grep -nE '^[[:space:]]*(- )?run:[[:space:]]*make setup[[:space:]]*$' "$WORKFLOW" | cut -d: -f1)
  verify=$(grep -nE '^[[:space:]]*(- )?run:[[:space:]]*make verify[[:space:]]*$' "$WORKFLOW" | cut -d: -f1)
  test -n "$setup"
  test -n "$verify"
  test "$setup" -lt "$verify"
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

it "INV-03：make verify が、すべての検査のターゲットを実行する" verify_runs_every_check
it "INV-03：CIの設定が make verify を呼ぶ" ci_calls_verify
it "INV-05：CIが、LinuxとmacOSの両方で検証規約を実行する" ci_on_linux_and_macos
it "INV-05：CIが、make setup で道具を入れる" ci_setup_before_verify
it "テストの実行は、テストが作った一時ファイルを残さない" run_leaves_no_temp_files
finish
