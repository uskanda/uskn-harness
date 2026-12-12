#!/bin/sh
# INV-02: every invariant in AGENTS.md has a test carrying its number, every number a test carries names an
# invariant, numbers are unique, and there are at most 30.
# The tests are the files the settings file beside AGENTS.md declares (`tests`), read with its `test_name`;
# without a settings file, the files under tests-dir, read as sh tests declared with `it "..."`.
# Usage: check-invariants.sh [AGENTS.md] [tests-dir]
set -eu
agents=${1:-AGENTS.md}
tests=${2:-tests}
max=30
root=$(cd "$(dirname "$agents")" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/harness-lib.sh
. "$here/harness-lib.sh"

invariants=$(sed -n 's/^- INV-\([0-9][0-9]*\):.*/\1/p' "$agents")
status=0

dups=$(printf '%s\n' "$invariants" | sed '/^$/d' | sort | uniq -d)
for n in $dups; do
  echo "check-invariants: INV-$n appears more than once in $agents"
  status=1
done

count=$(printf '%s\n' "$invariants" | sed '/^$/d' | wc -l | tr -d ' ')
if [ "$count" -gt "$max" ]; then
  echo "check-invariants: $count invariants in $agents; the limit is $max"
  status=1
fi

# A test carries a number when its name holds INV-xx.
carried=$(test_names "$tests" | grep -o 'INV-[0-9][0-9]*' | sed 's/INV-//' | sort -u || true)

for n in $invariants; do
  printf '%s\n' "$carried" | grep -qx "$n" || {
    echo "check-invariants: INV-$n has no test carrying its number"
    status=1
  }
done
for n in $carried; do
  printf '%s\n' "$invariants" | grep -qx "$n" || {
    echo "check-invariants: a test carries INV-$n, which is not in $agents"
    status=1
  }
done
exit "$status"
