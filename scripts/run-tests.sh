#!/bin/sh
# Run every tests/test-*.sh file; fail when any case fails.
# Each file runs with an empty user layer (INV-10): a new empty HOME, and no XDG config of the person's;
# and with a TMPDIR of its own.
# A hook's environment names the hook's repository (GIT_DIR and its relatives); drop it, so the tests' git
# commands act on the repositories the tests make.
set -u
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
status=0
for f in "${1:-tests}"/test-*.sh; do
  # The file's temporary files go under a folder of its own, removed with it when the file ends.
  base=$(mktemp -d "${TMPDIR:-/tmp}/uskn-run.XXXXXX")
  mkdir "$base/home" "$base/tmp"
  (unset XDG_CONFIG_HOME CLAUDE_CONFIG_DIR; HOME=$base/home TMPDIR=$base/tmp sh "$f") || status=1
  rm -rf "$base"
done
exit "$status"
