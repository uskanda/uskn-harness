# shellcheck shell=sh
# Shared by the evals, the improvement loops (README「計測と自己改善」), and update-plugins.sh. Source it after
# setting `here` to the scripts directory.
#   USKN_LOOP_ROOT    the clone the loops work on (default: the clone these scripts are in)
#   USKN_LOOP_STATE   where records are kept (default: .harness in that clone; git does not track it)
#   USKN_LOOP_CLAUDE  the Claude Code command (default: claude)
#   USKN_LOOP_BUDGET  the cost limit of one agent start, in US dollars (default: 5)
#   USKN_LOOP_EFFORT  the agents' effort (default: medium)

# shellcheck disable=SC2154
root=${USKN_LOOP_ROOT:-$(cd "$here/.." && pwd)}
state=${USKN_LOOP_STATE:-$root/.harness}
# shellcheck disable=SC2034
claude=${USKN_LOOP_CLAUDE:-claude}

# How many days a version of something from outside must have been out before a pin moves to it without a person, and
# before the version list's agent takes it: an attack through an upstream is mostly found within days.
# shellcheck disable=SC2034
WAIT_DAYS=7

# After how many days a person is told, or told again, of what waits for one: an entry of the version list that nobody
# has checked since, a pin that a person stopped, and a change that the checks of the pins stopped.
# shellcheck disable=SC2034
STALE_DAYS=90

# The variables a scrubbed command keeps: where things are, the terminal, the locale, and how to reach the
# network. Tokens, API keys, and the ssh agent's socket are not among them.
KEEP_ENV="HOME PATH USER LOGNAME SHELL TMPDIR TZ TERM LANG LC_ALL LC_CTYPE
HTTP_PROXY HTTPS_PROXY NO_PROXY http_proxy https_proxy no_proxy SSL_CERT_FILE NODE_EXTRA_CA_CERTS"

# state_dir: make the records' folder; it ignores itself, as the outcomes log's folder does.
state_dir() {
  mkdir -p "$state"
  [ -e "$state/.gitignore" ] || echo '*' >"$state/.gitignore"
}

# repo_slug: print owner/name of the repository on GitHub.
repo_slug() {
  if [ -n "${USKN_LOOP_REPO:-}" ]; then
    echo "$USKN_LOOP_REPO"
  else
    git -C "$root" remote get-url origin | sed -n 's|.*github\.com[:/]\(.*\)$|\1|p' | sed 's|\.git$||'
  fi
}

# days_before DATE N: print the date N days before DATE (both YYYY-MM-DD), with the date of GNU or of macOS.
days_before() {
  date -u -d "$1 $2 days ago" +%Y-%m-%d 2>/dev/null || date -u -j -v "-$2d" -f %Y-%m-%d "$1" +%Y-%m-%d
}

# days_since DATE N: succeed when DATE is N or more days before today, the caller's $today.
days_since() {
  # shellcheck disable=SC2154
  awk -v day="$1" -v limit="$(days_before "$today" "$2")" 'BEGIN { exit !(day <= limit) }'
}

# scrubbed COMMAND [ARGS...]: run COMMAND with only the variables of KEEP_ENV, and with git and the GitHub CLI
# pointed away from the person's configuration, so neither finds a credential helper or a sign-in.
scrubbed() {
  _empty=$(mktemp -d "${TMPDIR:-/tmp}/uskn-loop-gh.XXXXXX")
  for _v in $KEEP_ENV; do
    eval "_isset=\${$_v+yes}; _val=\${$_v-}"
    # shellcheck disable=SC2154
    if [ "$_isset" = yes ]; then set -- "$_v=$_val" "$@"; fi
  done
  _status=0
  env -i GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 \
    GH_CONFIG_DIR="$_empty" "$@" || _status=$?
  rm -rf "$_empty"
  return "$_status"
}

# effort_suffix: print what the agents' effort adds to a key of the eval records: nothing for medium, so a key
# without it, and every record kept before the effort was named, is a key of medium.
effort_suffix() {
  if [ "${USKN_LOOP_EFFORT:-medium}" != medium ]; then echo "-effort-$USKN_LOOP_EFFORT"; fi
}

# api_error OUTPUT: print the status and the kind of the API's error the agent start's output ends with, or nothing.
# A start at the subscription's usage limit ends so (eval.sh, loop.sh).
api_error() {
  LC_ALL=C awk '
    match($0, /"api_error_status" *: *[0-9]+/) {
      status = substr($0, RSTART, RLENGTH); sub(/^.*: */, "", status)
      kind = ""
      if (match($0, /"api_error" *: *"[^"]*"/) || match($0, /"api_error_type" *: *"[^"]*"/)) {
        kind = substr($0, RSTART, RLENGTH); sub(/^[^:]*: *"/, "", kind); sub(/"$/, "", kind)
      }
      found = status (kind == "" ? "" : " " kind)
    }
    END { if (found != "") print found }
  ' "$1"
}

# stop_reason OUTPUT: print why the agent start stopped before it finished, or nothing: `budget` when it reached
# its cost limit (--max-budget-usd), the result's other error subtype as it is, `no result` when it printed no
# result at all.
stop_reason() {
  LC_ALL=C awk '
    /"type" *: *"result"/ {
      seen = 1; why = ""
      if (match($0, /"subtype" *: *"[^"]*"/)) {
        why = substr($0, RSTART, RLENGTH); sub(/^[^:]*: *"/, "", why); sub(/"$/, "", why)
        if (why == "success") why = ""
        if (why == "error_max_budget_usd") why = "budget"
      }
    }
    END { if (!seen) print "no result"; else if (why != "") print why }
  ' "$1"
}
