#!/bin/sh
# Every row of the assumptions table has a fact, the version it was checked on, and how it was checked.
# Usage: check-assumptions.sh [docs/assumptions.md]
set -eu
file=${1:-docs/assumptions.md}
awk '
  function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
  /^\|/ {
    rows++
    if (rows <= 2) next          # header and separator
    line = $0
    sub(/^\|/, "", line); sub(/\|[ \t]*$/, "", line)
    n = split(line, cell, "|")
    if (n != 3) { printf "check-assumptions: line %d needs 3 cells, has %d\n", NR, n; bad = 1; next }
    for (i = 1; i <= 3; i++)
      if (trim(cell[i]) == "") { printf "check-assumptions: line %d has an empty cell %d\n", NR, i; bad = 1 }
  }
  END {
    if (rows < 2) { print "check-assumptions: no table"; bad = 1 }
    exit bad
  }
' "$file"
