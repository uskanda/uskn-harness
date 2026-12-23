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
# reading outside it, the home folder included, so a credential helper's files stay out of reach. Their `env`
# points git and the GitHub CLI away from the person's configuration inside the agent's Bash commands too: the
# variables of this start do not reach those. Claude Code 2.1.332 passes on only some of them (not
# GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM, or GH_CONFIG_DIR), so git still reads the person's global configuration.
# The wall is the sandbox: a credential helper cannot read its files in the home folder, and the deny rules stop
# a push and the GitHub CLI's writes.
# A folder added with --add-dir, such as the plugin an eval measures, is for reading (INV-08): the settings deny
# edits under it, and the sandbox takes the rule as a denied write.
deny=
_prev=
for _a in "$@"; do
  if [ "$_prev" = --add-dir ]; then
    _d=$(cd "$_a" && pwd | sed 's/[\\"]/\\&/g')
    deny="$deny      \"Edit(/$_d/**)\",
"
  fi
  _prev=$_a
done
# USKN_LOOP_MODEL names the agent's model, as when the default model's usage limit is reached; without it,
# Claude Code's default stands.
if [ -n "${USKN_LOOP_MODEL:-}" ]; then set -- --model "$USKN_LOOP_MODEL" "$@"; fi
# USKN_LOOP_EFFORT names the agent's effort (default: medium). It is named on every start, so a change of Claude
# Code's default effort does not change what the evals measure; eval.sh keeps its runs apart by it.
set -- --effort "${USKN_LOOP_EFFORT:-medium}" "$@"
mkdir -p "$dir/.claude"
USKN_DENY=$deny awk '
  { print }
  /"deny": *\[ *$/ { printf "%s", ENVIRON["USKN_DENY"] }
' "$here/loop-agent-settings.json" >"$dir/.claude/settings.local.json"

cd "$dir"
# CLAUDE_CODE_SUBPROCESS_ENV_SCRUB covers the variables Claude Code itself adds. Under it, Claude Code forces the
# default permission mode, so the tools the agent may use are named here; the sandbox of the local settings
# encloses what Bash runs. The cost limit is checked after a response, so a start costs one response at least.
scrubbed env CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1 "$claude" -p --max-budget-usd "${USKN_LOOP_BUDGET:-5}" \
  --output-format json --allowedTools Edit,Write,Bash --setting-sources project,local "$@" <"$prompt"
