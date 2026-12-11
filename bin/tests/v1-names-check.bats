#!/usr/bin/env bats
# Tests for docs/redesign-2026-12/tools/v1-names-check.sh: the v2 spec set must not carry names of v1 parts
# (docs/redesign-2026-12/decisions.md, Q7).

REPO="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
SCRIPT="$REPO/docs/redesign-2026-12/tools/v1-names-check.sh"

setup() {
  DIR="$BATS_TEST_TMPDIR/spec"
  mkdir -p "$DIR/docs/adr"
}

@test "a spec set without v1 names passes" {
  printf '%s\n' '# harness' 'The verify convention is make verify.' > "$DIR/README.md"
  run bash "$SCRIPT" "$DIR"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "a v1 part name is reported with file, line and name, and the check fails" {
  printf '%s\n' 'ok line' 'The bash-guard hook denies it.' > "$DIR/docs/adr/0001-x.md"
  run bash "$SCRIPT" "$DIR"
  [ "$status" -eq 1 ]
  [[ "$output" == *"docs/adr/0001-x.md:2"* ]] || false
  [[ "$output" == *"bash-guard"* ]] || false
}

@test "a Japanese v1 term and a reference to the v1 generation are reported" {
  printf '%s\n' '閉じた環境では動かない。' 'v1ではhookで止めていた。' > "$DIR/README.md"
  run bash "$SCRIPT" "$DIR"
  [ "$status" -eq 1 ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "a name inside a longer word is not a finding" {
  printf '%s\n' 'argv1 is the first argument.' > "$DIR/README.md"
  run bash "$SCRIPT" "$DIR"
  [ "$status" -eq 0 ]
}

@test "without a directory it exits 2" {
  run bash "$SCRIPT"
  [ "$status" -eq 2 ]
}
