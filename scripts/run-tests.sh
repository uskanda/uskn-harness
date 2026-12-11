#!/bin/sh
# Run every tests/test-*.sh file; fail when any case fails.
set -u
status=0
for f in "${1:-tests}"/test-*.sh; do
  sh "$f" || status=1
done
exit "$status"
