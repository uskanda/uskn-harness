# shellcheck shell=sh
# Shared by the evals and the improvement loops (README「計測と自己改善」). Source it after setting `here` to the
# scripts directory.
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

# The variables a scrubbed command keeps: where things are, the terminal, the locale, and how to reach the
# network. Tokens, API keys, and the ssh agent's socket are not among them.
KEEP_ENV="HOME PATH USER LOGNAME SHELL TMPDIR TZ TERM LANG LC_ALL LC_CTYPE
HTTP_PROXY HTTPS_PROXY NO_PROXY http_proxy https_proxy no_proxy SSL_CERT_FILE NODE_EXTRA_CA_CERTS"

# state_dir: make the records' folder; it ignores itself, as the outcomes log's folder does.
state_dir() {
  mkdir -p "$state"
  [ -e "$state/.gitignore" ] || echo '*' >"$state/.gitignore"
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
