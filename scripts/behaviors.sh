#!/bin/sh
# Print the current behaviors: the invariants of AGENTS.md, then the name of every test. Generated each time.
# The tests are found as scripts/check-invariants.sh finds them.
# Usage: behaviors.sh [AGENTS.md] [tests-dir]
set -eu
agents=${1:-AGENTS.md}
tests=${2:-tests}
root=$(cd "$(dirname "$agents")" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/harness-lib.sh
. "$here/harness-lib.sh"

echo "# 不変条件"
sed -n 's/^- \(INV-[0-9][0-9]*:.*\)/\1/p' "$agents"
echo
echo "# テスト"
test_names "$tests"
