#!/bin/sh
# The instructions common to every repository stay short: the template is at most 2,000 bytes (README「配布」).
# Usage: check-instructions.sh [templates/user/instructions.md]
set -eu
f=${1:-templates/user/instructions.md}
size=$(wc -c <"$f" | tr -d ' ')
if [ "$size" -gt 2000 ]; then
  echo "check-instructions: $f is $size bytes; the limit is 2000"
  exit 1
fi
