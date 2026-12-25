# shellcheck shell=sh
# Minimal test helpers. A test file sources this, declares cases with `it`, and ends with `finish`.
# A case whose name starts with INV-xx carries that invariant's number.

ROOT=$(cd "$(dirname "$0")/.." && pwd)
export ROOT
# The private settings of the machine the tests run on stay out of every case: this names a file that does not
# exist. A case about private settings names its own.
USKN_HARNESS_PRIVATE=${TMPDIR:-/tmp}/uskn-test-no-private-settings.json
export USKN_HARNESS_PRIVATE
_failures=0
_log=$(mktemp "${TMPDIR:-/tmp}/uskn-test-log.XXXXXX")

# it NAME COMMAND [ARGS...]: run COMMAND in a subshell; it passes when COMMAND exits 0.
it() {
  _name=$1
  shift
  # Not in an `if`: a shell ignores `set -e` inside a condition.
  (set -e; "$@") >"$_log" 2>&1
  _status=$?
  if [ "$_status" -eq 0 ]; then
    printf 'ok   %s\n' "$_name"
  else
    printf 'FAIL %s\n' "$_name"
    sed 's/^/     /' "$_log"
    _failures=$((_failures + 1))
  fi
}

finish() {
  rm -f "$_log"
  [ "$_failures" -eq 0 ]
}

# scratch: print a new empty directory under $TMPDIR.
scratch() {
  mktemp -d "${TMPDIR:-/tmp}/uskn-test.XXXXXX"
}

# fails COMMAND [ARGS...]: succeed only when COMMAND exits non-zero.
fails() {
  if "$@"; then
    echo "expected failure: $*"
    return 1
  fi
  return 0
}
