#!/usr/bin/env bats
# Tests for bin/plugin-validate (spec: claude-plugin-packaging, "検証を通る"). A fake claude on PATH plays both
# `claude plugin validate --strict <dir>` and `claude plugin validate <dir>`. The fixtures are real CI output: the
# claude.ai bin/ warning alone, and the same output with one more plugin warning.

REPO="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
SCRIPT="$REPO/bin/plugin-validate"
FIXTURES="$BATS_TEST_DIRNAME/fixtures/plugin-validate"

setup() {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  # FAKE_STRICT_OUT: the file the strict run prints; FAKE_STRICT_RC and FAKE_PLAIN_RC: the exit codes
  cat > "$BATS_TEST_TMPDIR/bin/claude" <<'EOF'
#!/bin/sh
[ "$1 $2" = "plugin validate" ] || exit 64
if [ "$3" = --strict ]; then
  [ -n "${FAKE_STRICT_OUT:-}" ] && cat "$FAKE_STRICT_OUT"
  exit "${FAKE_STRICT_RC:-0}"
fi
echo "plain validate $3"
exit "${FAKE_PLAIN_RC:-0}"
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/claude"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  unset FAKE_STRICT_OUT FAKE_STRICT_RC FAKE_PLAIN_RC
}

@test "--strict passes: the plugin passes and nothing is set aside" {
  printf 'Validating plugin: x\n\n✔ Validation passed\n' > "$BATS_TEST_TMPDIR/ok.txt"
  FAKE_STRICT_OUT="$BATS_TEST_TMPDIR/ok.txt" FAKE_STRICT_RC=0 run "$SCRIPT" plugins/p/
  [ "$status" -eq 0 ]
  [[ "$output" == *"Validation passed"* ]] || false
  [[ "$output" != *"set aside"* ]] || false
}

@test "only the claude.ai bin/ warning, plain validate passes: the plugin passes and says the warning was set aside" {
  FAKE_STRICT_OUT="$FIXTURES/bin-warning-only.txt" FAKE_STRICT_RC=1 FAKE_PLAIN_RC=0 run "$SCRIPT" plugins/p/
  [ "$status" -eq 0 ]
  [[ "$output" == *"Validation failed (--strict treats warnings as errors)"* ]] || false
  [ "$(printf '%s\n' "$output" | grep -c 'set aside')" -eq 1 ]
  [[ "$output" == *"claude.ai"*"bin/"*"set aside"* ]] || false
}

@test "the bin/ warning and another plugin warning: the plugin fails" {
  FAKE_STRICT_OUT="$FIXTURES/bin-and-other-warning.txt" FAKE_STRICT_RC=1 FAKE_PLAIN_RC=0 run "$SCRIPT" plugins/p/
  [ "$status" -ne 0 ]
  [[ "$output" == *'"missing.sh" does not exist'* ]] || false
  [[ "$output" != *"set aside"* ]] || false
}

@test "plain validate fails too: the plugin fails even when only the bin/ warning shows" {
  FAKE_STRICT_OUT="$FIXTURES/bin-warning-only.txt" FAKE_STRICT_RC=1 FAKE_PLAIN_RC=1 run "$SCRIPT" plugins/p/
  [ "$status" -ne 0 ]
  [[ "$output" != *"set aside"* ]] || false
}

@test "a strict failure with no plugin warning section it can read fails (fail closed)" {
  printf 'Validating plugin: x\n\nsomething went wrong\n' > "$BATS_TEST_TMPDIR/odd.txt"
  FAKE_STRICT_OUT="$BATS_TEST_TMPDIR/odd.txt" FAKE_STRICT_RC=1 FAKE_PLAIN_RC=0 run "$SCRIPT" plugins/p/
  [ "$status" -ne 0 ]
  [[ "$output" != *"set aside"* ]] || false
}

@test "a warning count that differs from the items listed fails (fail closed)" {
  sed -e 's/Found 1 warning:/Found 2 warnings:/' "$FIXTURES/bin-warning-only.txt" > "$BATS_TEST_TMPDIR/count.txt"
  FAKE_STRICT_OUT="$BATS_TEST_TMPDIR/count.txt" FAKE_STRICT_RC=1 FAKE_PLAIN_RC=0 run "$SCRIPT" plugins/p/
  [ "$status" -ne 0 ]
  [[ "$output" != *"set aside"* ]] || false
}

@test "make verify-plugin runs every plugin through bin/plugin-validate" {
  run grep -E 'bin/plugin-validate "\$\$p"' "$REPO/Makefile"
  [ "$status" -eq 0 ]
}
