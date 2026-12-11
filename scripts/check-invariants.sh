#!/bin/sh
# INV-02: every invariant in AGENTS.md has a test carrying its number, every number a test carries names an
# invariant, numbers are unique, and there are at most 30.
# Usage: check-invariants.sh [AGENTS.md] [tests-dir]
set -eu
agents=${1:-AGENTS.md}
tests=${2:-tests}
max=30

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

# A test carries a number when its `it` line names INV-xx.
carried=$(cat "$tests"/*.sh 2>/dev/null | sed -n 's/^[[:space:]]*it "\(.*\)".*/\1/p' |
  grep -o 'INV-[0-9][0-9]*' | sed 's/INV-//' | sort -u)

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
