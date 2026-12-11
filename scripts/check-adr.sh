#!/bin/sh
# Each ADR is at most 60 lines and holds at most 5 numbered decisions under its decision heading.
# Usage: check-adr.sh [adr-dir]
set -eu
dir=${1:-docs/adr}
status=0
for f in "$dir"/*.md; do
  [ -e "$f" ] || continue
  lines=$(wc -l <"$f" | tr -d ' ')
  if [ "$lines" -gt 60 ]; then
    echo "check-adr: $f has $lines lines; the limit is 60"
    status=1
  fi
  decisions=$(awk '
    /^## / { inside = ($0 ~ /^## 決定[[:space:]]*$/); next }
    inside && /^[0-9]+\. / { n++ }
    END { print n + 0 }
  ' "$f")
  if [ "$decisions" -gt 5 ]; then
    echo "check-adr: $f has $decisions decisions; the limit is 5"
    status=1
  fi
done
exit "$status"
