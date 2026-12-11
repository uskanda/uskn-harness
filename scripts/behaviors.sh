#!/bin/sh
# Print the current behaviors: the invariants of AGENTS.md, then the name of every test. Generated each time.
# Usage: behaviors.sh [AGENTS.md] [tests-dir]
set -eu
agents=${1:-AGENTS.md}
tests=${2:-tests}

echo "# 不変条件"
sed -n 's/^- \(INV-[0-9][0-9]*:.*\)/\1/p' "$agents"
echo
echo "# テスト"
for f in "$tests"/test-*.sh; do
  [ -e "$f" ] || continue
  sed -n 's/^[[:space:]]*it "\(.*\)".*/\1/p' "$f"
done
