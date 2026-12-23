#!/bin/sh
# Run every tests/test-*.sh file; fail when any case fails.
# Each file runs with an empty user layer (INV-10): a new empty HOME, and no XDG config of the person's;
# and with a TMPDIR of its own.
# A hook's environment names the hook's repository (GIT_DIR and its relatives); drop it, so the tests' git
# commands act on the repositories the tests make.
# Output: a passing case prints nothing, so a passing run is one line with the count; a failing case prints its name
# and log in full, as tests/lib.sh writes them. USKN_TEST_VERBOSE=1, or CI, lists every case.
set -u
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
verbose=${USKN_TEST_VERBOSE:-}
if [ -z "$verbose" ] && [ -n "${CI:-}" ]; then verbose=1; fi
status=0 passed=0 failed=0
for f in "${1:-tests}"/test-*.sh; do
  # The file's temporary files go under a folder of its own, removed with it when the file ends.
  base=$(mktemp -d "${TMPDIR:-/tmp}/uskn-run.XXXXXX")
  mkdir "$base/home" "$base/tmp"
  file_status=0
  (unset XDG_CONFIG_HOME CLAUDE_CONFIG_DIR; HOME=$base/home TMPDIR=$base/tmp sh "$f") >"$base/out" 2>&1 || file_status=1
  passed=$((passed + $(grep -c '^ok   ' "$base/out")))
  failed=$((failed + $(grep -c '^FAIL ' "$base/out")))
  if [ -n "$verbose" ]; then
    cat "$base/out"
  elif [ "$file_status" -ne 0 ]; then
    echo "$f:"
    grep -v '^ok   ' "$base/out"
  fi
  if [ "$file_status" -ne 0 ]; then
    status=1
    # A file that stopped before reporting a failing case still counts as one failure.
    grep -q '^FAIL ' "$base/out" || failed=$((failed + 1))
  fi
  rm -rf "$base"
done
if [ "$failed" -gt 0 ]; then
  echo "tests: $passed passed, $failed failed"
else
  echo "tests: $passed passed"
fi
exit "$status"
