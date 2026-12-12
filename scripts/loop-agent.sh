#!/bin/sh
# Start the agent of an eval or of a loop: `claude -p` in DIR, with the prompt read from PROMPT-FILE.
# The agent gets no git or GitHub credentials and no API key, and every start carries a cost limit (INV-12).
# Pushing, and opening pull requests and issues, is the work of scripts/loop.sh, outside the agent.
# Usage: loop-agent.sh DIR PROMPT-FILE [claude arguments...]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/loop-lib.sh
. "$here/loop-lib.sh"

[ $# -ge 2 ] || { echo "usage: loop-agent.sh DIR PROMPT-FILE [claude arguments...]" >&2; exit 2; }
dir=$1
prompt=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
shift 2

# The person's configuration is still on disk. The local settings of the working folder keep the agent from
# reading outside it, the home folder included, so a credential helper's files stay out of reach.
mkdir -p "$dir/.claude"
cp "$here/loop-agent-settings.json" "$dir/.claude/settings.local.json"

cd "$dir"
# CLAUDE_CODE_SUBPROCESS_ENV_SCRUB covers the variables Claude Code itself adds.
scrubbed env CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1 "$claude" -p --max-budget-usd "${USKN_LOOP_BUDGET:-5}" \
  --output-format json --permission-mode acceptEdits --setting-sources project,local "$@" <"$prompt"
