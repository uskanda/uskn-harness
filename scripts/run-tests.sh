#!/bin/sh
# Run every tests/test-*.sh file; fail when any case fails.
# Each file runs with an empty user layer (INV-10): a new empty HOME, and no XDG config of the person's.
set -u
status=0
for f in "${1:-tests}"/test-*.sh; do
  home=$(mktemp -d "${TMPDIR:-/tmp}/uskn-home.XXXXXX")
  (unset XDG_CONFIG_HOME CLAUDE_CONFIG_DIR; HOME=$home sh "$f") || status=1
  rm -rf "$home"
done
exit "$status"
