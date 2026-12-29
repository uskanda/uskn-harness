#!/bin/sh
# INV-12, the evals, and the improvement loops (README「計測と自己改善」).
# Every case builds a small world under $TMPDIR: a bare origin, the loop's clone, a folder of eval tasks, and
# stand-ins for `claude` and `gh` that write down how they were called. Nothing reaches the network.
# The tests write small shell scripts, so `$` inside single quotes is meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
# shellcheck source=tests/json-lib.sh
. "$(dirname "$0")/json-lib.sh"

LOOP="$ROOT/scripts/loop.sh"
EVAL="$ROOT/scripts/eval.sh"
AGENT="$ROOT/scripts/loop-agent.sh"
TODAY=2026-12-12
SHA=3d3c42e5aac5ba805825da76410c181273ba90b1

# world: print a new world W.
#   W/origin.git  bare; main and stable at the first commit
#   W/clone       the loop's clone: versions.txt (checked today), docs/assumptions.md (one old row, one current),
#                 docs/parts.md (skills alpha and beta; beta carries the owner's mark), plugin/skills/{alpha,beta}
#   W/tasks       one eval task, `answer`: the agent writes `ok` into the file `answer`
#   W/bin         claude and gh stand-ins; W/version and W/model are what claude reports; line N of W/plan is what
#                 the Nth eval run writes into `answer` (`ok` when the plan is shorter); `limit` there makes that
#                 start end with the API's error instead, `budget` with the stop at the cost limit (and `budget`
#                 in `answer`, a fail); W/probe, when it is there, is all the start of the model's probe prints, and
#                 W/versions-out all the start of the version list's agent prints
#                 W/bin/finder stands in for scripts/find-versions.js (W/log/finder: its arguments): it finds a newer
#                 release, and changes the list only with W/bump there; with W/stuck, it finds nothing it can use
#   W/log         args, env, prompts (first lines), prompts-full, gh (arguments), body (the body files gh was given)
world() {
  w=$(scratch)
  mkdir -p "$w/bin" "$w/log" "$w/tasks/tasks/answer"
  git init -q --bare -b main "$w/origin.git"
  git init -q -b main "$w/clone"
  git -C "$w/clone" remote add origin "$w/origin.git"
  git -C "$w/clone" config user.email test@example.invalid
  git -C "$w/clone" config user.name test
  git -C "$w/clone" config commit.gpgsign false
  mkdir -p "$w/clone/docs"
  for s in alpha beta; do
    mkdir -p "$w/clone/plugin/skills/$s"
    printf '%s\n' '---' "name: $s" "description: The $s skill." '---' >"$w/clone/plugin/skills/$s/SKILL.md"
  done
  printf '%s\n' "# kind name ref checksum checked platform url" \
    "action actions/checkout $SHA - $TODAY - -" >"$w/clone/versions.txt"
  printf '%s\n' "# 前提" "" "| 事実 | 確かめた版 | 確かめ方 |" "|---|---|---|" \
    "| 古い版で確かめた事実 | 1.0.0 | 見た |" \
    "| 今の版で確かめた事実 | 2.0.0 | 見た |" >"$w/clone/docs/assumptions.md"
  printf '%s\n' "# 部品台帳" "" "| 部品 | 仮説 | センサー | 退役の条件 | 所有者の指定 |" "|---|---|---|---|---|" \
    '| `plugin/skills/alpha` | 仮説 | `eval: answer` | 条件 |  |' \
    '| `plugin/skills/beta` | 仮説 | `eval: answer` | 条件 | 残す |' >"$w/clone/docs/parts.md"
  git -C "$w/clone" add -A
  git -C "$w/clone" commit -q -m first
  git -C "$w/clone" push -q origin main main:stable
  git -C "$w/clone" fetch -q origin

  echo 'Write the word ok into the file named answer.' >"$w/tasks/tasks/answer/prompt.md"
  echo 'test "$(cat "$1/answer")" = ok' >"$w/tasks/tasks/answer/grade.sh"

  echo "2.0.0 (Claude Code)" >"$w/version"
  echo model-a >"$w/model"
  : >"$w/plan"
  cat >"$w/bin/claude" <<EOF
#!/bin/sh
W=$w
EOF
  cat >>"$w/bin/claude" <<'EOF'
if [ "${1:-}" = --version ]; then cat "$W/version"; exit 0; fi
printf '%s\n' "$*" >>"$W/log/args"
env >>"$W/log/env"
prompt=$(cat)
printf '%s\n' "$prompt" | sed -n 1p >>"$W/log/prompts"
printf '%s\n' "$prompt" >>"$W/log/prompts-full"
case $prompt in
  "Reply with the word ok.")
    if [ -f "$W/probe" ]; then cat "$W/probe"; exit 1; fi
    ;;
  *"file named answer"*)
    n=$(($(cat "$W/runs" 2>/dev/null || echo 0) + 1))
    echo "$n" >"$W/runs"
    a=$(sed -n "${n}p" "$W/plan")
    echo "${a:-ok}" >answer
    # A plan line of `limit`: the start ends with the API's error, as at the subscription's usage limit.
    if [ "$a" = limit ]; then
      printf '{"type":"result","is_error":true,"api_error_status":429,"api_error_type":"rate_limit_error",'
      printf '"result":"You have hit your limit","total_cost_usd":0,"duration_ms":600}\n'
      exit 1
    fi
    if [ "$a" = budget ]; then
      printf '{"type":"result","subtype":"error_max_budget_usd","is_error":true,"total_cost_usd":5.1,'
      printf '"duration_ms":900,"modelUsage":{"%s":{"costUSD":5.1}}}\n' "$(cat "$W/model")"
      exit 1
    fi
    ;;
  *versions.txt*)
    if [ -f "$W/versions-out" ]; then cat "$W/versions-out"; exit 1; fi
    if [ -f "$W/agent-edits" ]; then sh "$W/agent-edits"; fi
    if [ -f "$W/bump" ]; then sed 's/ 2026-01-01 / 2026-12-12 /' versions.txt >v.tmp && mv v.tmp versions.txt; fi
    ;;
esac
printf '{"type":"result","result":"ok","total_cost_usd":0.01,"modelUsage":{"%s":{"costUSD":0.01}}}\n' "$(cat "$W/model")"
EOF
  cat >"$w/bin/gh" <<EOF
#!/bin/sh
W=$w
EOF
  cat >>"$w/bin/gh" <<'EOF'
printf '%s\n' "$*" >>"$W/log/gh"
while [ $# -gt 0 ]; do
  if [ "$1" = --body-file ]; then cat "$2" >>"$W/log/body"; fi
  shift
done
EOF
  cat >"$w/bin/finder" <<EOF
#!/bin/sh
W=$w
EOF
  cat >>"$w/bin/finder" <<'EOF'
printf '%s\n' "$*" >>"$W/log/finder"
[ "$1" = move ] || exit 0
if [ -f "$W/stuck" ]; then printf 'stuck\tactions/old\t上流に接続できなかった\n'; exit 0; fi
if [ -f "$W/bump" ]; then sed 's/ 2026-01-01 / 2026-12-12 /' "$2/versions.txt" >"$W/v.tmp" && mv "$W/v.tmp" "$2/versions.txt"; fi
printf 'moved\tactions/old\tv1.0.0\tv1.1.0\t2026-11-01\n'
EOF
  chmod +x "$w/bin/claude" "$w/bin/gh" "$w/bin/finder"
  echo "$w"
}

# in_world W COMMAND...: run COMMAND with the loop's settings pointing into W.
in_world() {
  _w=$1
  shift
  USKN_LOOP_ROOT="$_w/clone" USKN_LOOP_CLAUDE="$_w/bin/claude" USKN_LOOP_GH="$_w/bin/gh" USKN_LOOP_FINDER="$_w/bin/finder" \
    USKN_EVAL_TASKS="$_w/tasks" USKN_LOOP_TODAY=$TODAY USKN_LOOP_REPO=owner/repo USKN_LOOP_PAUSE=0 "$@"
}

# seen W VERSION MODEL: the previous run saw this Claude Code version and this model.
seen() {
  mkdir -p "$1/clone/.harness/loop"
  echo "$2" >"$1/clone/.harness/loop/claude-version"
  echo "$3" >"$1/clone/.harness/loop/model"
}

# advance_main W: a new commit on origin's main; prints it.
advance_main() {
  echo change >>"$1/clone/plugin/skills/alpha/SKILL.md"
  git -C "$1/clone" commit -q -am second
  git -C "$1/clone" push -q origin main
  git -C "$1/clone" fetch -q origin
  git -C "$1/clone" rev-parse HEAD
}

# stale_entry W: main's version list gains an entry last checked in January.
stale_entry() {
  echo "action actions/old $SHA - 2026-01-01 - -" >>"$1/clone/versions.txt"
  git -C "$1/clone" commit -q -am "古い項目"
  git -C "$1/clone" push -q origin main main:stable
  git -C "$1/clone" fetch -q origin
}

ref() {
  git -C "$1/origin.git" rev-parse --verify --quiet "$2"
}

push_only_loop_and_stable() {
  w=$(world)
  c=$(advance_main "$w")
  fails in_world "$w" sh "$LOOP" push "$c" refs/heads/main
  fails in_world "$w" sh "$LOOP" push "$c" refs/heads/feature
  fails in_world "$w" sh "$LOOP" push "$c" refs/heads/loopy
  fails in_world "$w" sh "$LOOP" push "$c" refs/tags/loop/x
  fails in_world "$w" sh "$LOOP" push "$c" loop/x
  fails ref "$w" refs/heads/feature
  fails ref "$w" refs/heads/loopy
  in_world "$w" sh "$LOOP" push "$c" refs/heads/loop/x
  test "$(ref "$w" refs/heads/loop/x)" = "$c"
  in_world "$w" sh "$LOOP" push "$c" refs/heads/stable
  test "$(ref "$w" refs/heads/stable)" = "$c"
}

pr_is_draft_with_results() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 2.0.0 model-a
  touch "$w/bump"
  in_world "$w" sh "$LOOP" run
  grep -q '^pr create ' "$w/log/gh"
  grep '^pr create ' "$w/log/gh" | grep -q -- '--draft'
  fails grep -q '^issue create ' "$w/log/gh"
  grep -q '評価の結果' "$w/log/body"
  grep -q '| answer |' "$w/log/body"
  # The change sits on a loop/ branch; main is as it was.
  branch=$(git -C "$w/origin.git" for-each-ref --format='%(refname)' 'refs/heads/loop/*')
  test -n "$branch"
  git -C "$w/origin.git" show "$branch:versions.txt" | grep -q "actions/old $SHA - 2026-12-12"
  test "$(ref "$w" refs/heads/main)" = "$(git -C "$w/clone" rev-parse HEAD)"
}

no_change_is_issue() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 2.0.0 model-a
  in_world "$w" sh "$LOOP" run
  grep -q '^issue create ' "$w/log/gh"
  fails grep -q '^pr create ' "$w/log/gh"
  grep -q 'actions/old' "$w/log/body"
  test -z "$(git -C "$w/origin.git" for-each-ref 'refs/heads/loop/*')"
}

merges_pins_alone() {
  for f in loop.sh eval.sh loop-agent.sh loop-lib.sh loop-pins.sh; do
    test -f "$ROOT/scripts/$f"
  done
  pins=$ROOT/scripts/loop-pins.sh
  set -- "$ROOT/scripts/loop.sh" "$ROOT/scripts/eval.sh" "$ROOT/scripts/loop-agent.sh" "$ROOT/scripts/loop-lib.sh"
  fails grep -nE 'pr +merge' "$@"
  fails grep -nE 'pr +ready|/merge|ready_for_review|auto-?merge|draft=false|--admin' "$@" "$pins"
  # GitHub is reached only through "$gh": to open a draft pull request or an issue, and for the pins of the external
  # skills and plugins, to open, look at, and merge their pull request (tests/test-loop-pins.sh).
  fails grep -nE '(^|[;&|(] *)gh +[a-z]' "$@" "$pins"
  grep -hE '"\$gh" ' "$@" >"$TMPDIR/gh-calls"
  test -s "$TMPDIR/gh-calls"
  # And to close the loop's own pull request for the assumptions that a newer one replaces (tests/test-assumptions.sh).
  test "$(grep -c '"\$gh" pr close "\$number" ' "$TMPDIR/gh-calls")" = 1
  grep -v '"\$gh" pr close "\$number" ' "$TMPDIR/gh-calls" >"$TMPDIR/gh-rest"
  fails grep -vE '"\$gh" (pr create --draft|pr list|issue create) ' "$TMPDIR/gh-rest"
  grep -hE '"\$gh" ' "$pins" >"$TMPDIR/gh-calls"
  test "$(grep -c '"\$gh" pr merge "\$url" .*--match-head-commit "\$commit"' "$TMPDIR/gh-calls")" = 1
  test "$(grep -c 'pr merge' "$TMPDIR/gh-calls")" = 1
  fails grep -vE '"\$gh" (pr (view|merge|create) |issue create |api "repos/[^ ]*/commits/\$commit/check-runs" )' "$TMPDIR/gh-calls"
}

# external_entry W: main's version list pins an external skill at the first commit of W/up, its upstream.
external_entry() {
  git init -q -b main "$1/up"
  git -C "$1/up" config user.email test@example.invalid
  git -C "$1/up" config user.name test
  git -C "$1/up" config commit.gpgsign false
  mkdir "$1/up/s"
  echo Text. >"$1/up/s/SKILL.md"
  git -C "$1/up" add -A
  git -C "$1/up" commit -q -m one
  echo "skill s $(git -C "$1/up" rev-parse HEAD) - 2026-01-01 - file://$1/up#s" >>"$1/clone/versions.txt"
  git -C "$1/clone" commit -q -am "外部のスキル"
  git -C "$1/clone" push -q origin main main:stable
  git -C "$1/clone" fetch -q origin
}

# The step of the pins comes before the agents: a night that stops at the usage limit has done it, and what it merged
# is evaluated the same night.
run_starts_with_pins() {
  w=$(world)
  external_entry "$w"
  seen "$w" 2.0.0 model-a
  echo '{"type":"result","is_error":true,"api_error_status":429,"result":"You have hit your limit"}' >"$w/probe"
  if in_world "$w" sh "$LOOP" run 2>"$w/err"; then return 1; fi
  grep -qxF "$TODAY file://$w/up $(git -C "$w/up" rev-parse HEAD)" "$w/clone/.harness/loop/upstreams"
  rm "$w/probe"
  c=$(advance_main "$w")
  git -C "$w/origin.git" update-ref refs/heads/loop/pins-x "$c"
  git -C "$w/origin.git" update-ref refs/heads/main "$c^"
  echo "https://github.com/owner/repo/pull/7 loop/pins-x $c $TODAY" >"$w/clone/.harness/loop/pins-pr"
  cat >>"$w/bin/gh" <<EOF
case "\$(tail -n 1 "$w/log/gh")" in
  "pr view "*) echo OPEN ;;
  *"/commits/$c/check-runs "*) echo success ;;
  "pr merge "*) git -C "$w/origin.git" update-ref refs/heads/main $c ;;
esac
EOF
  in_world "$w" sh "$LOOP" run
  grep -q '^pr merge ' "$w/log/gh"
  test "$(ref "$w" refs/heads/stable)" = "$c"
}

advance_needs_pass() {
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  fails in_world "$w" sh "$LOOP" advance "$c"
  test "$(ref "$w" refs/heads/stable)" = "$first"
  # With the record of a pass, the same command moves the reference.
  in_world "$w" sh "$EVAL" compare "$c" "$first"
  in_world "$w" sh "$LOOP" advance "$c"
  test "$(ref "$w" refs/heads/stable)" = "$c"
  # A commit the evals failed is refused too.
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  printf '%s\n' ng ng ng >"$w/plan"
  fails in_world "$w" sh "$EVAL" compare "$c" "$first"
  fails in_world "$w" sh "$LOOP" advance "$c"
  test "$(ref "$w" refs/heads/stable)" = "$first"
}

stable_follows_passing_main() {
  w=$(world)
  seen "$w" 2.0.0 model-a
  c=$(advance_main "$w")
  in_world "$w" sh "$LOOP" run
  test "$(ref "$w" refs/heads/stable)" = "$c"
  # A commit that fails stays behind.
  w=$(world)
  seen "$w" 2.0.0 model-a
  first=$(ref "$w" refs/heads/stable)
  advance_main "$w" >/dev/null
  printf '%s\n' ng ng ng >"$w/plan"
  in_world "$w" sh "$LOOP" run
  test "$(ref "$w" refs/heads/stable)" = "$first"
}

follow_on_new_version() {
  w=$(world)
  seen "$w" 2.0.0 model-a
  in_world "$w" sh "$LOOP" run
  fails grep -q 'file named answer' "$w/log/prompts"
  fails test -s "$w/log/gh"
  w=$(world)
  seen "$w" 1.0.0 model-a
  in_world "$w" sh "$LOOP" run
  grep -q 'file named answer' "$w/log/prompts"
  grep '^issue create ' "$w/log/gh" | grep -q '追随'
  grep -q '| answer |' "$w/log/body"
  test "$(cat "$w/clone/.harness/loop/claude-version")" = 2.0.0
}

follow_lists_old_assumptions() {
  w=$(world)
  seen "$w" 1.0.0 model-a
  in_world "$w" sh "$LOOP" run
  grep -q '古い版で確かめた事実' "$w/log/body"
  fails grep -q '今の版で確かめた事実' "$w/log/body"
}

remeasure_on_new_model() {
  w=$(world)
  seen "$w" 2.0.0 model-old
  in_world "$w" sh "$LOOP" run
  grep '^issue create ' "$w/log/gh" | grep -q '部品の測り直し'
  grep -q '^| `plugin/skills/alpha` |' "$w/log/body"
  grep -q '^| `plugin/skills/beta` |' "$w/log/body"
  # Each part was left out of the plugin the agent was given, one at a time.
  grep -q -- '--plugin-dir' "$w/log/args"
  test "$(cat "$w/clone/.harness/loop/model")" = model-a
  # The same model again: nothing is measured.
  w=$(world)
  seen "$w" 2.0.0 model-a
  in_world "$w" sh "$LOOP" run
  fails test -s "$w/log/gh"
}

# The report of a re-measurement where leaving out either part changes nothing.
remeasure_report() {
  w=$(world)
  in_world "$w" sh "$LOOP" remeasure "$(ref "$w" refs/heads/stable)" >"$w/report"
  cat "$w/report"
}

kept_part_not_proposed() {
  remeasure_report >/dev/null
  sed -n '/^## 退役の提案/,$p' "$w/report" >"$w/proposals"
  grep -q 'plugin/skills/alpha' "$w/proposals"
  fails grep -q 'plugin/skills/beta' "$w/proposals"
}

kept_part_still_measured() {
  remeasure_report >/dev/null
  sed '/^## 退役の提案/,$d' "$w/report" >"$w/results"
  grep '^| `plugin/skills/beta` |' "$w/results" | grep -q '3/3'
  grep '^| `plugin/skills/beta` |' "$w/results" | grep -q '残す'
}

stale_versions_listed() {
  w=$(world)
  printf '%s\n' "# kind name ref checksum checked platform url" \
    "action actions/fresh $SHA - 2026-09-13 - -" \
    "action actions/old $SHA - 2026-09-12 - -" \
    "action actions/older $SHA - 2025-12-31 - -" \
    "skill external-skill $SHA - 2025-12-31 - https://example.invalid/r#s" \
    "plugin external-plugin $SHA - 2025-12-31 - https://example.invalid/r#p" >"$w/v.txt"
  in_world "$w" sh "$LOOP" stale "$w/v.txt" >"$w/stale"
  cat "$w/stale"
  grep -q 'actions/old ' "$w/stale"
  grep -q 'actions/older ' "$w/stale"
  fails grep -q 'actions/fresh' "$w/stale"
  # The external skills and plugins move on their own way, which waits (scripts/loop-pins.sh).
  fails grep -q 'external-' "$w/stale"
}

# The agent of the version list takes no release younger than seven days, for the packages that npm brings in too.
versions_agent_waits() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 2.0.0 model-a
  in_world "$w" sh "$LOOP" run
  sed -n '/versions.txt/,$p' "$w/log/prompts-full" >"$w/prompt"
  cat "$w/prompt"
  grep -q 'out for 7 days' "$w/prompt"
  grep -q -- '--before=2026-12-05' "$w/prompt"
}

agent_without_credentials() {
  w=$(world)
  mkdir "$w/work"
  echo 'hello' >"$w/prompt"
  GH_TOKEN=gh-secret GITHUB_TOKEN=github-secret GH_ENTERPRISE_TOKEN=x SSH_AUTH_SOCK=/nonexistent/agent.sock \
    GIT_ASKPASS=/bin/echo GIT_SSH_COMMAND='ssh -i key' GITLAB_TOKEN=gl-secret \
    in_world "$w" sh "$AGENT" "$w/work" "$w/prompt"
  cat "$w/log/env" "$w/log/args"
  fails grep -qE '^(GH_TOKEN|GH_ENTERPRISE_TOKEN|GITHUB_|GITLAB_|SSH_|GIT_ASKPASS|GIT_SSH)' "$w/log/env"
  fails grep -q secret "$w/log/env"
  # git finds no credential helper of the person's, and gh no sign-in.
  grep -qx 'GIT_CONFIG_GLOBAL=/dev/null' "$w/log/env"
  grep -qx 'GIT_TERMINAL_PROMPT=0' "$w/log/env"
  grep -q '^GH_CONFIG_DIR=' "$w/log/env"
  # A cost limit on every start.
  grep -qE -- '--max-budget-usd [0-9]' "$w/log/args"
  USKN_LOOP_BUDGET=1.5 in_world "$w" sh "$AGENT" "$w/work" "$w/prompt"
  grep -q -- '--max-budget-usd 1.5' "$w/log/args"
}

# Claude Code forces the default permission mode on a start whose environment is scrubbed, so a permission mode
# allows nothing there; the tools are named instead.
agent_tools_listed() {
  w=$(world)
  mkdir "$w/work"
  echo 'hello' >"$w/prompt"
  in_world "$w" sh "$AGENT" "$w/work" "$w/prompt"
  cat "$w/log/args"
  grep -qE -- '--allowedTools [A-Za-z,]*Edit' "$w/log/args"
  grep -qE -- '--allowedTools [A-Za-z,]*Write' "$w/log/args"
  grep -qE -- '--allowedTools [A-Za-z,]*Bash' "$w/log/args"
  fails grep -q -- '--permission-mode' "$w/log/args"
}

# The variables of the agent's start do not reach the commands its Bash tool runs, so the settings carry them.
# Claude Code 2.1.332 passes on only some of those, so the wall is the settings' block on reads outside the
# working folder (docs/assumptions.md).
agent_settings_hide_config() {
  w=$(world)
  mkdir "$w/work"
  echo 'hello' >"$w/prompt"
  in_world "$w" sh "$AGENT" "$w/work" "$w/prompt"
  json_paths "$w/work/.claude/settings.local.json" >"$w/paths"
  cat "$w/paths"
  grep -qx 'env.GIT_CONFIG_GLOBAL=/dev/null' "$w/paths"
  grep -qx 'env.GIT_CONFIG_SYSTEM=/dev/null' "$w/paths"
  grep -qx 'env.GIT_TERMINAL_PROMPT=0' "$w/paths"
  grep -q '^env.GH_CONFIG_DIR=' "$w/paths"
  grep -qx 'permissions.blockReadsOutsideWorkingDirectories=true' "$w/paths"
  grep -qx 'sandbox.enabled=true' "$w/paths"
  grep -qx 'sandbox.allowUnsandboxedCommands=false' "$w/paths"
}

# The agent gets no MCP tools: neither the connectors of the person's claude.ai account, which --setting-sources does not
# keep out (docs/assumptions.md), nor a server of Claude Code's own. They can write outside this machine, and what an
# eval measures would change with them.
agent_without_mcp_tools() {
  w=$(world)
  mkdir "$w/work"
  echo 'hello' >"$w/prompt"
  in_world "$w" sh "$AGENT" "$w/work" "$w/prompt"
  json_paths "$w/work/.claude/settings.local.json" >"$w/paths"
  cat "$w/paths" "$w/log/args"
  grep -qx 'disableClaudeAiConnectors=true' "$w/paths"
  grep -qxF 'permissions.deny[]=mcp__*' "$w/paths"
  # The start reads the settings of the working folder, which hold these.
  grep -qE -- '--setting-sources [a-z,]*local' "$w/log/args"
}

no_api_key() {
  w=$(world)
  seen "$w" 1.0.0 model-old
  ANTHROPIC_API_KEY=sk-secret ANTHROPIC_AUTH_TOKEN=tok-secret in_world "$w" sh "$LOOP" run
  test -s "$w/log/env"
  fails grep -qE '^ANTHROPIC_(API_KEY|AUTH_TOKEN)=' "$w/log/env"
  fails grep -q secret "$w/log/env"
}

three_runs_and_noise() {
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  # The commit: 2 of 3. The base: 3 of 3, then 2 of 3, so the noise is 1 and a difference of 1 is none.
  printf '%s\n' ok ok ng ok ok ok ok ok ng >"$w/plan"
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report"
  cat "$w/report"
  test "$(cat "$w/runs")" = 9
  grep '^| answer |' "$w/report" | grep -q '差なし'
  grep '^| answer |' "$w/report" | grep -q '2/3'
  # Without noise, the same difference is a regression.
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  printf '%s\n' ok ok ng >"$w/plan"
  fails in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report"
  cat "$w/report"
  grep '^| answer |' "$w/report" | grep -q '悪化'
}

pass_recorded() {
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  fails in_world "$w" sh "$EVAL" passed "$c"
  in_world "$w" sh "$EVAL" compare "$c" "$first"
  in_world "$w" sh "$EVAL" passed "$c"
  # The results are kept by commit: asking again runs nothing.
  in_world "$w" sh "$EVAL" compare "$c" "$first"
  test "$(cat "$w/runs")" = 9
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  printf '%s\n' ng ng ng >"$w/plan"
  fails in_world "$w" sh "$EVAL" compare "$c" "$first"
  fails in_world "$w" sh "$EVAL" passed "$c"
}

# costly W: from here on, the claude stand-in reports this cost, this duration, and two models for every start.
costly() {
  sed '$d' "$1/bin/claude" >"$1/bin/claude.new"
  cat >>"$1/bin/claude.new" <<'EOF'
echo 'a warning on the error stream' >&2
printf '{"type":"result","duration_ms":61000,"duration_api_ms":5,"result":"ok","total_cost_usd":0.25,'
printf '"modelUsage":{"model-a":{"costUSD":0.2,"n":{"x":1}},"model-b":{"costUSD":0.05}}}\n'
EOF
  mv "$1/bin/claude.new" "$1/bin/claude"
  chmod +x "$1/bin/claude"
}

# The cost log: one line per agent start, tab-separated: time, set, task, run, cost, duration, models.
cost_logged_per_start() {
  w=$(world)
  costly "$w"
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  in_world "$w" sh "$EVAL" compare "$c" "$first" >/dev/null
  log=$w/clone/.harness/evals/costs.tsv
  cat "$log"
  test "$(wc -l <"$log" | tr -d ' ')" = 9
  # Every line: a UTC time, the set of runs, the task, the run's number, dollars, milliseconds, the models.
  tab=$(printf '\t')
  fails grep -vE "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z${tab}[0-9a-f]{40}\.default\.[12]${tab}answer${tab}[123]${tab}0\.25${tab}61000${tab}model-a,model-b\$" "$log"
  test "$(grep -c "^[^${tab}]*${tab}$c\.default\.1${tab}" "$log")" = 3
  test "$(grep -c "^[^${tab}]*${tab}$first\.default\.2${tab}" "$log")" = 3
  # Kept results start no agent, so they add no line.
  in_world "$w" sh "$EVAL" compare "$c" "$first" >/dev/null
  test "$(wc -l <"$log" | tr -d ' ')" = 9
}

cost_total_in_report() {
  w=$(world)
  costly "$w"
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report"
  cat "$w/report"
  # 9 starts of 0.25 dollars and 61 seconds each.
  test "$(grep -c '^- 費用：' "$w/report")" = 1
  grep '^- 費用：' "$w/report" | grep -q '2\.25ドル'
  grep '^- 費用：' "$w/report" | grep -q '9分9秒'
  grep '^- 費用：' "$w/report" | grep -q '9回'
}

# A start that printed no result (a crash, a timeout) is logged with `-`, and the eval goes on.
cost_unreadable_is_logged() {
  w=$(world)
  costly "$w"
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  sed '$d' "$w/bin/claude" | sed '$d' >"$w/bin/claude.new"
  echo 'echo "claude: something went wrong"' >>"$w/bin/claude.new"
  mv "$w/bin/claude.new" "$w/bin/claude"
  chmod +x "$w/bin/claude"
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report"
  cat "$w/report" "$w/clone/.harness/evals/costs.tsv"
  tab=$(printf '\t')
  test "$(grep -c "${tab}answer${tab}[123]${tab}-${tab}-${tab}-\$" "$w/clone/.harness/evals/costs.tsv")" = 9
  grep '^| answer |' "$w/report" | grep -q '3/3'
  grep '^- 費用：' "$w/report" | grep -q '読めなかった起動が9回'
}

# A failed run leaves what it takes to read why: evals/failed/<set of runs>/<task>-<run>/ holds the working folder
# (work), what the agent start printed (agent.out), and what the grading printed (grade.out).
failed_run_is_kept() {
  w=$(world)
  costly "$w"
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  echo 'test "$(cat "$1/answer")" = ok || { echo "the answer is not ok"; echo "on the error stream" >&2; exit 1; }' \
    >"$w/tasks/tasks/answer/grade.sh"
  # The commit's set: the second run fails. The base's second set: the third run fails.
  printf '%s\n' ok ng ok ok ok ok ok ok ng >"$w/plan"
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report"
  cat "$w/report"
  kept=$w/clone/.harness/evals/failed
  find "$kept" | sort
  test "$(cat "$kept/$c.default.1/answer-2/work/answer")" = ng
  grep -q '"total_cost_usd":0.25' "$kept/$c.default.1/answer-2/agent.out"
  grep -q 'a warning on the error stream' "$kept/$c.default.1/answer-2/agent.out"
  grep -q 'the answer is not ok' "$kept/$c.default.1/answer-2/grade.out"
  grep -q 'on the error stream' "$kept/$c.default.1/answer-2/grade.out"
  test "$(cat "$kept/$first.default.2/answer-3/work/answer")" = ng
  # The report says where they are.
  grep -q '^- 不合格の回の作業フォルダー：.*evals/failed' "$w/report"
}

passed_run_is_not_kept() {
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  printf '%s\n' ok ng ok >"$w/plan"
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report" || true
  kept=$w/clone/.harness/evals/failed
  test -d "$kept/$c.default.1/answer-2"
  fails test -e "$kept/$c.default.1/answer-1"
  fails test -e "$kept/$c.default.1/answer-3"
  fails test -e "$kept/$first.default.1"
  fails test -e "$kept/$first.default.2"
  # Nothing failed: nothing is kept, and the report has no line for it.
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report"
  fails test -e "$w/clone/.harness/evals/failed"
  fails grep -q '不合格の回の作業フォルダー' "$w/report"
}

# A start that ended with the API's error (the usage limit, an overloaded service) measured nothing: its set of
# runs is not kept and no pass or fail is recorded, so a later run measures it again.
api_error_not_scored() {
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  # The base's second set: its second start hits the limit.
  printf '%s\n' ok ok ok ok ok ok ok limit ok >"$w/plan"
  if in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report" 2>"$w/err"; then return 1; fi
  cat "$w/report" "$w/err"
  grep -q '429' "$w/err"
  fails test -e "$w/clone/.harness/evals/$c.result"
  fails test -e "$w/clone/.harness/evals/runs/$first.default.2"
  fails in_world "$w" sh "$EVAL" passed "$c"
  # The start that measured nothing is not graded, so it is not kept as a failed run.
  fails test -e "$w/clone/.harness/evals/failed/$first.default.2/answer-2"
  # It is still a start: the cost log has its line.
  tab=$(printf '\t')
  test "$(grep -c "${tab}$first\.default\.2${tab}" "$w/clone/.harness/evals/costs.tsv")" = 2
  # Asked again, only the set that was not kept runs.
  : >"$w/plan"
  echo 0 >"$w/runs"
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report"
  test "$(cat "$w/runs")" = 3
  in_world "$w" sh "$EVAL" passed "$c"
}

api_error_stops_loop() {
  w=$(world)
  seen "$w" 2.0.0 model-a
  first=$(ref "$w" refs/heads/stable)
  advance_main "$w" >/dev/null
  # The base's second set hits the limit.
  printf '%s\n' ok ok ok ok ok ok ok limit >"$w/plan"
  if in_world "$w" sh "$LOOP" run 2>"$w/err"; then return 1; fi
  cat "$w/err"
  test "$(ref "$w" refs/heads/stable)" = "$first"
  grep -q 'stable stays' "$w/err"
  grep -q '429' "$w/err"
  fails grep -q 'did not pass' "$w/err"
  fails test -e "$w/log/gh"
}

api_error_opens_no_pr() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 2.0.0 model-a
  touch "$w/bump"
  # The eval of the version change: its first start hits the limit.
  echo limit >"$w/plan"
  if in_world "$w" sh "$LOOP" run 2>"$w/err"; then return 1; fi
  cat "$w/err"
  grep -q '429' "$w/err"
  fails grep -q '^pr create ' "$w/log/gh"
  test -z "$(git -C "$w/origin.git" for-each-ref 'refs/heads/loop/*')"
  # Not marked as reported, so the next run tries again.
  fails test -e "$w/clone/.harness/loop/versions-reported"
}

# The owner keeps a part whose task is not written: the report's line of missing tasks leaves its sensor out.
missing_task_of_kept_part_not_listed() {
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  printf '%s\n' '| `plugin/skills/gamma` | 仮説 | `eval: unwritten` | 条件 |  |' \
    '| `plugin/skills/delta` | 仮説 | `eval: not-planned` | 条件 | 残す |' >>"$w/clone/docs/parts.md"
  git -C "$w/clone" commit -q -am "台帳に2行"
  c=$(git -C "$w/clone" rev-parse HEAD)
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report"
  cat "$w/report"
  grep '課題のリポジトリに無いもの' "$w/report" | grep -q 'unwritten'
  fails grep -q 'not-planned' "$w/report"
}

# An extra plugin, such as a third party's on trial, joins the commit's parts for an eval asked by hand. Its runs
# are kept under their own key, so they never stand in for the runs of the commit's parts alone.
eval_with_extra_plugin() {
  w=$(world)
  c=$(git -C "$w/clone" rev-parse HEAD)
  mkdir -p "$w/extra/.claude-plugin"
  echo '{"name": "trial"}' >"$w/extra/.claude-plugin/plugin.json"
  # The eval names the folder as pwd prints it: a TMPDIR ending in a slash makes `//` in $w, as on macOS.
  extra=$(cd "$w/extra" && pwd)
  # In subshells: a shell in POSIX mode keeps an assignment made before a function after the call.
  (USKN_EVAL_WITH="$w/extra" in_world "$w" sh "$EVAL" score "$c" 1 >"$w/with")
  cat "$w/log/args"
  test "$(grep -c -- "--plugin-dir $extra" "$w/log/args")" = 3
  grep -- "--plugin-dir $extra" "$w/log/args" | grep -q -- '--plugin-dir [^ ]*/src/plugin'
  test -f "$w/clone/.harness/evals/runs/$c.default-with-trial.1"
  test ! -e "$w/clone/.harness/evals/runs/$c.default.1"
  # The plain runs are their own, and start no agent with the extra plugin.
  in_world "$w" sh "$EVAL" score "$c" 1 >/dev/null
  test "$(cat "$w/runs")" = 6
  test "$(grep -c -- "--plugin-dir $extra" "$w/log/args")" = 3
  # A folder that is not a plugin is refused before any agent starts.
  (USKN_EVAL_WITH="$w/nothing" fails in_world "$w" sh "$EVAL" score "$c" 2)
  test "$(cat "$w/runs")" = 6
  # The daily run judges the commit's parts alone, whatever the environment it was started from carries.
  w2=$(world)
  seen "$w2" 1.0.0 model-old
  (USKN_EVAL_WITH="$w/extra" in_world "$w2" sh "$LOOP" run)
  test -s "$w2/log/args"
  fails grep -q -- "$extra" "$w2/log/args"
  fails grep -q '^USKN_EVAL_WITH=' "$w2/log/env"
}

# The skill folders of the plugins and the tools the user layer installed, such as textlint, are folders the agent
# reads in a person's session. The block on reads outside the working folder hides them in the eval's working
# folder, so the eval adds them as working folders (docs/assumptions.md).
eval_adds_plugin_and_tools() {
  w=$(world)
  c=$(git -C "$w/clone" rev-parse HEAD)
  mkdir -p "$w/home/.claude/uskn-harness/tools/bin"
  tools=$(cd "$w/home/.claude/uskn-harness/tools" && pwd)
  (HOME="$w/home" in_world "$w" sh "$EVAL" score "$c" 1 >/dev/null)
  cat "$w/log/args"
  test "$(grep -c -- '--add-dir [^ ]*/src/plugin' "$w/log/args")" = 3
  test "$(grep -c -- "--add-dir $tools" "$w/log/args")" = 3
  # Without the tools in the user layer, only the plugin is added.
  w=$(world)
  c=$(git -C "$w/clone" rev-parse HEAD)
  mkdir -p "$w/home"
  (HOME="$w/home" in_world "$w" sh "$EVAL" score "$c" 1 >/dev/null)
  test "$(grep -c -- '--add-dir [^ ]*/src/plugin' "$w/log/args")" = 3
  fails grep -q -- '--add-dir [^ ]*/tools' "$w/log/args"
}

# INV-08: a folder added for reading stays closed to writes. `--add-dir` makes it a working folder, so the agent's
# settings deny edits under it; the sandbox takes the same rule as a denied write.
agent_added_dirs_read_only() {
  w=$(world)
  mkdir "$w/work" "$w/ro"
  ro=$(cd "$w/ro" && pwd)
  echo 'hello' >"$w/prompt"
  in_world "$w" sh "$AGENT" "$w/work" "$w/prompt" --add-dir "$w/ro"
  grep -q -- "--add-dir $w/ro" "$w/log/args"
  json_paths "$w/work/.claude/settings.local.json" >"$w/paths"
  cat "$w/paths"
  grep -qxF "permissions.deny[]=Edit(/$ro/**)" "$w/paths"
  # The rules the settings already carry stay.
  grep -qxF 'permissions.deny[]=Bash(*git push*)' "$w/paths"
  grep -qx 'permissions.blockReadsOutsideWorkingDirectories=true' "$w/paths"
}

# The person can name the agent's model, as when one model's usage limit is reached. Without it, Claude Code's
# default stands.
agent_model_named() {
  w=$(world)
  mkdir "$w/work"
  echo 'hello' >"$w/prompt"
  (USKN_LOOP_MODEL=opus in_world "$w" sh "$AGENT" "$w/work" "$w/prompt")
  grep -q -- '--model opus' "$w/log/args"
  : >"$w/log/args"
  in_world "$w" sh "$AGENT" "$w/work" "$w/prompt"
  test -s "$w/log/args"
  fails grep -q -- '--model' "$w/log/args"
}

# The agent's effort is named on every start, so a change of Claude Code's default does not move what is measured.
agent_effort_named() {
  w=$(world)
  mkdir "$w/work"
  echo 'hello' >"$w/prompt"
  in_world "$w" sh "$AGENT" "$w/work" "$w/prompt"
  grep -q -- '--effort medium' "$w/log/args"
  : >"$w/log/args"
  (USKN_LOOP_EFFORT=xhigh in_world "$w" sh "$AGENT" "$w/work" "$w/prompt")
  grep -q -- '--effort xhigh' "$w/log/args"
  fails grep -q -- '--effort medium' "$w/log/args"
}

# A record without an effort in its key is a record of medium: medium reads it, and another effort runs its own.
eval_key_has_effort() {
  w=$(world)
  c=$(git -C "$w/clone" rev-parse HEAD)
  in_world "$w" sh "$EVAL" score "$c" 1 >/dev/null
  test "$(cat "$w/runs")" = 3
  (USKN_LOOP_EFFORT=medium in_world "$w" sh "$EVAL" score "$c" 1 >/dev/null)
  test "$(cat "$w/runs")" = 3
  (USKN_LOOP_EFFORT=xhigh in_world "$w" sh "$EVAL" score "$c" 1 >/dev/null)
  test "$(cat "$w/runs")" = 6
  test -f "$w/clone/.harness/evals/runs/$c.default-effort-xhigh.1"
  test -f "$w/clone/.harness/evals/runs/$c.default.1"
}

# measurable_world: print a world whose ledger also holds a part sensed by a test only.
measurable_world() {
  w=$(world)
  mkdir -p "$w/clone/scripts"
  echo 'exit 0' >"$w/clone/scripts/check.sh"
  echo '| `scripts/check.sh` | 仮説 | test: 検査のテスト | 条件 |  |' >>"$w/clone/docs/parts.md"
  git -C "$w/clone" add -A
  git -C "$w/clone" commit -q -m third
  git -C "$w/clone" push -q origin main:main main:stable
  git -C "$w/clone" fetch -q origin
  echo "$w"
}

# A part whose sensor is a test only is not touched by the eval tasks: it is listed apart, not left out.
remeasure_lists_unmeasurable() {
  w=$(measurable_world)
  c=$(ref "$w" refs/heads/stable)
  in_world "$w" sh "$LOOP" remeasure "$c" >"$w/report"
  cat "$w/report"
  fails test -e "$w/clone/.harness/evals/runs/$c-without-scripts_check.sh.default.1"
  sed -n '/^## 測れない部品/,/^## /p' "$w/report" | grep -q 'scripts/check.sh'
  sed -n '/^## 退役の提案/,$p' "$w/report" | fails grep -q 'scripts/check.sh'
  fails grep -q '^| `scripts/check.sh` |' "$w/report"
  # The parts with an eval sensor are measured as before.
  grep -q '^| `plugin/skills/alpha` |' "$w/report"
}

# The control: the whole plugin left out, once, beside the parts. It is never a retirement proposal.
remeasure_has_plugin_control() {
  w=$(measurable_world)
  c=$(ref "$w" refs/heads/stable)
  in_world "$w" sh "$LOOP" remeasure "$c" >"$w/report"
  cat "$w/report"
  test -f "$w/clone/.harness/evals/runs/$c-without-plugin.default.1"
  grep -q 'プラグインなし' "$w/report"
  sed -n '/^## 退役の提案/,$p' "$w/report" | fails grep -q '`plugin`'
  # Two base sets, two parts, and the control: five sets of three starts.
  test "$(cat "$w/runs")" = 15
}

# cost_plan W: the stand-in's Nth eval start costs line N of W/costplan (0.25 when the plan is shorter).
cost_plan() {
  sed '$d' "$1/bin/claude" >"$1/bin/claude.new"
  cat >>"$1/bin/claude.new" <<'EOF'
n=$(cat "$W/runs" 2>/dev/null || echo 0)
c=$(sed -n "${n}p" "$W/costplan" 2>/dev/null)
printf '{"type":"result","duration_ms":61000,"result":"ok","total_cost_usd":%s,"modelUsage":{"model-a":{}}}\n' "${c:-0.25}"
EOF
  mv "$1/bin/claude.new" "$1/bin/claude"
  chmod +x "$1/bin/claude"
}

# The cost and the time per task and in total, beside the noise of the two base sets. They change no verdict.
cost_compared_in_report() {
  w=$(world)
  cost_plan "$w"
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  # The commit's set comes first: its three starts cost twice as much.
  printf '%s\n' 0.5 0.5 0.5 >"$w/costplan"
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report"
  cat "$w/report"
  grep -q '^| answer | 0.75 / 0.75 / 1.50 | 増 | 3分3秒 / 3分3秒 / 3分3秒 | 差なし |' "$w/report"
  grep -q '^| 合計 | 0.75 / 0.75 / 1.50 | 増 |' "$w/report"
  grep -q '^結果：合格' "$w/report"
  in_world "$w" sh "$EVAL" passed "$c"
}

# A group with a start whose cost or time could not be read is not compared, and the report says so.
cost_unread_not_compared() {
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  # The plain stand-in prints a cost and no duration.
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report"
  cat "$w/report"
  grep '^| answer |' "$w/report" | grep -q '比べない'
  grep '^| answer | 0.03 / 0.03 / 0.03 | 差なし |' "$w/report"
}

# The re-measurement shows the cost and the time of each part's set against the base sets.
remeasure_shows_cost() {
  w=$(world)
  cost_plan "$w"
  c=$(ref "$w" refs/heads/stable)
  in_world "$w" sh "$LOOP" remeasure "$c" >"$w/report"
  cat "$w/report"
  grep '^| `plugin/skills/alpha` |' "$w/report" | grep -q '費用 差なし、時間 差なし'
}

# A part's runs that measured nothing (the API's error) stop the re-measurement: no row, no proposal.
remeasure_stops_on_api_error() {
  w=$(world)
  c=$(ref "$w" refs/heads/stable)
  # The two base sets pass; the first start with alpha left out hits the limit.
  printf '%s\n' ok ok ok ok ok ok limit >"$w/plan"
  if in_world "$w" sh "$LOOP" remeasure "$c" >"$w/report" 2>"$w/err"; then return 1; fi
  cat "$w/report" "$w/err"
  fails grep -q '^- `plugin/skills/alpha`' "$w/report"
}

# The follow-up compares tonight's runs with the previous version's runs of the same effort.
follow_reads_same_effort() {
  w=$(world)
  seen "$w" 1.0.0 model-a
  s=$(ref "$w" refs/heads/stable)
  mkdir -p "$w/clone/.harness/evals/runs"
  echo 'answer 1' >"$w/clone/.harness/evals/runs/$s.1.0.0-model-a-effort-xhigh.1"
  echo 'answer 1' >"$w/clone/.harness/evals/runs/$s.1.0.0-model-a-effort-xhigh.2"
  (USKN_LOOP_EFFORT=xhigh in_world "$w" sh "$LOOP" run)
  cat "$w/log/body"
  grep -q '^| answer | 1/3 | 1/3 | 3/3 |' "$w/log/body"
}

# A compare at another effort keeps its own result: it neither reads nor replaces the result of medium.
compare_result_per_effort() {
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  in_world "$w" sh "$EVAL" compare "$c" "$first" >/dev/null
  echo 0 >"$w/runs"
  printf '%s\n' ng ng ng >"$w/plan"
  (USKN_LOOP_EFFORT=xhigh fails in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report")
  cat "$w/report"
  test "$(cat "$w/runs")" = 9
  in_world "$w" sh "$EVAL" passed "$c"
  (USKN_LOOP_EFFORT=xhigh fails in_world "$w" sh "$EVAL" passed "$c")
}

# trigger_world: print a world whose plugin has two skill-trigger cases, and whose claude stand-in answers
# `claude plugin eval` (W/log/eval: its arguments; W/no-json: it writes no result) and the two audits
# (W/audit: the text of their result; W/audit-out: all that their start prints).
trigger_world() {
  w=$(world)
  for c in alpha-call-1 alpha-skip-1; do
    mkdir -p "$w/clone/plugin/evals/$c/graders"
    printf '%s\n' '---' 'max_turns: 6' '---' '' 'Do the thing.' >"$w/clone/plugin/evals/$c/prompt.md"
  done
  printf '%s\n' '---' 'type: tool_used' 'tool: Skill' "input_match: '\"skill\"\\s*:\\s*\"(?:[\\w-]+:)?alpha\"'" '---' \
    >"$w/clone/plugin/evals/alpha-call-1/graders/skill.md"
  printf '%s\n' '---' 'type: tool_used' 'tool: Skill' "input_match: '\"skill\"\\s*:\\s*\"(?:[\\w-]+:)?alpha\"'" \
    'min: 0' 'max: 0' '---' >"$w/clone/plugin/evals/alpha-skip-1/graders/skill.md"
  git -C "$w/clone" add -A
  git -C "$w/clone" commit -q -m cases
  git -C "$w/clone" push -q origin main:main main:stable
  git -C "$w/clone" fetch -q origin
  {
    sed -n 1,2p "$w/bin/claude"
    cat <<'EOF'
if [ "${1:-} ${2:-}" = "plugin eval" ]; then
  printf '%s\n' "$*" >>"$W/log/eval"
  [ ! -f "$W/no-json" ] || exit 1
  out=
  while [ $# -gt 0 ]; do
    if [ "$1" = --json ]; then out=$2; fi
    shift
  done
  printf '{"schemaVersion":1,"cases":[{"name":"alpha-call-1","aggregates":{"score":1}},' >"$out"
  printf '{"name":"alpha-skip-1","aggregates":{"score":0}}],"aggregates":{"overallScore":0.5}}\n' >>"$out"
  exit 1
fi
EOF
    sed -n '3,$p' "$w/bin/claude" | sed '$d'
    cat <<'EOF'
case $prompt in
  */doctor*|*/claude-api*)
    if [ -f "$W/audit-out" ]; then cat "$W/audit-out"; exit 1; fi
    r=$(cat "$W/audit" 2>/dev/null || echo "audit finding: an old instruction")
    printf '{"type":"result","result":"%s","total_cost_usd":0.01,"modelUsage":{"%s":{}}}\n' "$r" "$(cat "$W/model")"
    exit 0
    ;;
esac
EOF
    sed -n '$p' "$w/bin/claude"
  } >"$w/bin/claude.new"
  mv "$w/bin/claude.new" "$w/bin/claude"
  chmod +x "$w/bin/claude"
  echo "$w"
}

# The command runs the cases on the plugin of a commit, once each, without the baseline, kept local.
skill_trigger_command() {
  w=$(trigger_world)
  c=$(ref "$w" refs/heads/stable)
  # A case failed, so the command fails too.
  if in_world "$w" sh "$ROOT/scripts/skill-trigger.sh" "$c" >"$w/out"; then return 1; fi
  cat "$w/out" "$w/log/eval"
  for a in '--runs 1' '--ablation none' '--no-publish' '--trust-plugin' '--json' '--max-cost-usd'; do
    grep -q -- "$a" "$w/log/eval"
  done
  grep -q '^- `alpha-call-1`：呼ばれるべき依頼で、呼ばれた（合格）' "$w/out"
  grep -q '^- `alpha-skip-1`：呼ばれてはいけない依頼で、呼ばれた（不合格）' "$w/out"
  # A case the result does not hold did not run: it says so.
  mkdir -p "$w/clone/plugin/evals/alpha-call-2/graders"
  cp "$w/clone/plugin/evals/alpha-call-1/prompt.md" "$w/clone/plugin/evals/alpha-call-2/"
  cp "$w/clone/plugin/evals/alpha-call-1/graders/skill.md" "$w/clone/plugin/evals/alpha-call-2/graders/"
  git -C "$w/clone" add -A
  git -C "$w/clone" commit -q -m more
  status=0
  in_world "$w" sh "$ROOT/scripts/skill-trigger.sh" HEAD >"$w/out" || status=$?
  test "$status" = 3
  grep -q '^- `alpha-call-2`：結果に無い' "$w/out"
  # No result: it says so, and fails.
  touch "$w/no-json"
  if in_world "$w" sh "$ROOT/scripts/skill-trigger.sh" "$c" >"$w/out"; then return 1; fi
  grep -q '動かなかった' "$w/out"
}

# On the night of a new model, the re-measurement's issue carries the skill-trigger results, one line a case.
skill_trigger_on_new_model() {
  w=$(trigger_world)
  seen "$w" 2.0.0 model-old
  in_world "$w" sh "$LOOP" run
  test -s "$w/log/eval"
  sed -n '/^## スキルが呼ばれるかの試験/,$p' "$w/log/body" | grep -q 'alpha-call-1'
  # The same model and the same descriptions: the cases do not run.
  : >"$w/log/eval"
  in_world "$w" sh "$LOOP" run
  fails test -s "$w/log/eval"
}

# A change of a skill's description on stable runs the cases too, and reports them in an issue of their own.
skill_trigger_on_new_description() {
  w=$(trigger_world)
  seen "$w" 2.0.0 model-a
  in_world "$w" sh "$LOOP" run
  fails test -s "$w/log/eval"
  sed 's/^description: .*/description: The alpha skill, put another way./' "$w/clone/plugin/skills/alpha/SKILL.md" \
    >"$w/s" && mv "$w/s" "$w/clone/plugin/skills/alpha/SKILL.md"
  git -C "$w/clone" commit -q -am description
  git -C "$w/clone" push -q origin main
  in_world "$w" sh "$LOOP" run
  test -s "$w/log/eval"
  grep '^issue create ' "$w/log/gh" | grep -q 'スキルが呼ばれるかの試験'
  # Cases that did not run do not stop the loop.
  w=$(trigger_world)
  seen "$w" 2.0.0 model-old
  touch "$w/no-json"
  in_world "$w" sh "$LOOP" run
  grep -q '動かなかった' "$w/log/body"
}

# On the night of a new model, the follow-up's issue carries the two audits; their starts cannot edit.
audits_on_new_model() {
  w=$(trigger_world)
  seen "$w" 2.0.0 model-old
  in_world "$w" sh "$LOOP" run
  grep -q '^/doctor prompt-audit' "$w/log/prompts"
  grep -q '^/claude-api harness-audit' "$w/log/prompts"
  grep -- '--disallowedTools' "$w/log/args" | grep -q 'Edit'
  grep -- '--disallowedTools' "$w/log/args" | grep -q 'Bash'
  sed -n '/^## 2つの監査/,$p' "$w/log/body" | grep -q 'audit finding: an old instruction'
  # A new version with the same model: the follow-up runs without the audits.
  w=$(trigger_world)
  seen "$w" 1.0.0 model-a
  in_world "$w" sh "$LOOP" run
  grep '^issue create ' "$w/log/gh" | grep -q '追随'
  fails grep -q '^/doctor' "$w/log/prompts"
  fails grep -q '^## 2つの監査' "$w/log/body"
}

# The issue is public: an audit's text that names the person's home folder is left out, and the issue says so.
audit_keeps_home_out() {
  w=$(trigger_world)
  seen "$w" 2.0.0 model-old
  mkdir -p "$w/home"
  home=$(cd "$w/home" && pwd)
  echo "stale line in $home/.claude/CLAUDE.md" >"$w/audit"
  (HOME="$home" in_world "$w" sh "$LOOP" run)
  fails grep -q 'CLAUDE.md' "$w/log/body"
  sed -n '/^## 2つの監査/,$p' "$w/log/body" | grep -q '載せない'
}

# A home folder whose name looks like a mail address is still seen: masking the addresses does not hide it first.
audit_keeps_address_home_out() {
  w=$(trigger_world)
  c=$(ref "$w" refs/heads/stable)
  mkdir -p "$w/home/me@corp.example"
  home=$(cd "$w/home/me@corp.example" && pwd)
  echo "stale line in $home/.claude/CLAUDE.md" >"$w/audit"
  (HOME="$home" in_world "$w" sh "$LOOP" audits "$c") >"$w/report"
  cat "$w/report"
  fails grep -q 'CLAUDE.md' "$w/report"
  grep -q '載せない' "$w/report"
}

# Claude Code tells the agent the account's mail address: the public issue shows none, and keeps the rest of the text.
audit_hides_addresses() {
  w=$(trigger_world)
  c=$(ref "$w" refs/heads/stable)
  echo '宛先はsome.one+x@mail.example.comです。hyperframes@uskn-harness と textlint@16.1.4 は残る。' >"$w/audit"
  in_world "$w" sh "$LOOP" audits "$c" >"$w/report"
  cat "$w/report"
  fails grep -q 'mail.example' "$w/report"
  fails grep -q 'some.one' "$w/report"
  grep -q '宛先は（.*）です。hyperframes@uskn-harness と textlint@16.1.4 は残る。' "$w/report"
}

# A run that ended with the API's error (the sign-in, the usage limit) measured nothing: no case is graded.
skill_trigger_api_error_unmeasured() {
  w=$(trigger_world)
  c=$(ref "$w" refs/heads/stable)
  sed 's/"aggregates":{"score":1}}/"arms":{"with":[{"error":"API error: 401 authentication_error"}]},"aggregates":{"score":0}}/' \
    "$w/bin/claude" >"$w/bin/claude.new"
  mv "$w/bin/claude.new" "$w/bin/claude"
  chmod +x "$w/bin/claude"
  status=0
  in_world "$w" sh "$ROOT/scripts/skill-trigger.sh" "$c" >"$w/out" || status=$?
  cat "$w/out"
  test "$status" = 3
  grep -q '測れなかった' "$w/out"
  grep -q '401' "$w/out"
  fails grep -q '不合格' "$w/out"
}

# A long audit result is cut to fit the issue, and the cut is marked.
audit_cut_is_marked() {
  w=$(trigger_world)
  c=$(ref "$w" refs/heads/stable)
  awk 'BEGIN { for (i = 0; i < 3000; i++) printf "finding %04d ", i }' >"$w/audit"
  in_world "$w" sh "$LOOP" audits "$c" >"$w/report"
  grep -q 'finding 0000' "$w/report"
  fails grep -q 'finding 2999' "$w/report"
  grep -q '以下を切った' "$w/report"
}

# An audit that stopped before its end says why, and is not reported as one that had nothing to say.
audit_stop_noted() {
  w=$(trigger_world)
  c=$(ref "$w" refs/heads/stable)
  echo '{"type":"result","subtype":"error_max_budget_usd","is_error":true,"total_cost_usd":5.2}' >"$w/audit-out"
  in_world "$w" sh "$LOOP" audits "$c" >"$w/report"
  cat "$w/report"
  grep -q '費用の上限' "$w/report"
  fails grep -q '結果が無かった' "$w/report"
  echo '{"type":"result","subtype":"error_max_turns","is_error":true,"total_cost_usd":0.2}' >"$w/audit-out"
  in_world "$w" sh "$LOOP" audits "$c" >"$w/report"
  cat "$w/report"
  grep -q 'error_max_turns' "$w/report"
}

# The model's probe at the usage limit: the run says so, with what the start answered, and keeps all it printed.
probe_limit_logged() {
  w=$(world)
  seen "$w" 2.0.0 model-a
  echo '{"type":"result","subtype":"success","is_error":true,"api_error_status":429,"result":"You have hit your limit · resets 5am"}' >"$w/probe"
  if in_world "$w" sh "$LOOP" run 2>"$w/err"; then return 1; fi
  cat "$w/err"
  grep -q 'model is unknown' "$w/err"
  grep -q '429' "$w/err"
  grep -q 'You have hit your limit' "$w/err"
  fails grep -q 'signed in' "$w/err"
  grep -q '429' "$w/clone/.harness/loop/probe.out"
  fails test -e "$w/log/gh"
  # A start that printed nothing: the sign-in is the likely cause.
  : >"$w/probe"
  if in_world "$w" sh "$LOOP" run 2>"$w/err"; then return 1; fi
  cat "$w/err"
  grep -q 'printed nothing; is Claude Code signed in' "$w/err"
}

# The version list's agent at the usage limit did no work: no issue, no pull request, and the next run tries again.
versions_agent_limit_retried() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 2.0.0 model-a
  echo '{"type":"result","subtype":"success","is_error":true,"api_error_status":429,"result":"You have hit your limit · resets 5am"}' >"$w/versions-out"
  if in_world "$w" sh "$LOOP" run 2>"$w/err"; then return 1; fi
  cat "$w/err"
  grep -q '429' "$w/err"
  fails test -e "$w/log/gh"
  fails test -e "$w/clone/.harness/loop/versions-reported"
  rm "$w/versions-out"
  in_world "$w" sh "$LOOP" run
  grep '^issue create ' "$w/log/gh" | grep -q '版の更新'
}

# The version list's agent stopped at its cost limit: the report says it may not have finished.
versions_agent_budget_noted() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 2.0.0 model-a
  echo '{"type":"result","subtype":"error_max_budget_usd","is_error":true,"total_cost_usd":5.2}' >"$w/versions-out"
  in_world "$w" sh "$LOOP" run
  grep '^issue create ' "$w/log/gh" | grep -q '版の更新'
  grep -q '費用の上限' "$w/log/body"
}

# The version list's agent is asked to say what kept it from checking an entry. Its answer can hold text from outside
# pages and the issue is public, so the answer stays on the loop's machine and the issue says where.
versions_agent_answer_kept() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 2.0.0 model-a
  echo '{"type":"result","subtype":"success","result":"upstream unreachable: proxy refused","total_cost_usd":0.1}' >"$w/versions-out"
  in_world "$w" sh "$LOOP" run
  cat "$w/log/body"
  grep -q 'what stopped you' "$w/log/prompts-full"
  grep -q 'upstream unreachable' "$w/clone/.harness/loop/versions.out"
  grep -q 'versions\.out' "$w/log/body"
  fails grep -q 'upstream unreachable' "$w/log/body"
}

# The releases are looked for outside the agent, which cannot reach them: it gets what was found, and the report too.
versions_found_outside() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 2.0.0 model-a
  touch "$w/bump"
  in_world "$w" sh "$LOOP" run
  grep -q '^move ' "$w/log/finder"
  grep -q 'actions/old.*v1\.0\.0.*v1\.1\.0' "$w/log/prompts-full"
  grep -q 'actions/old.*v1\.0\.0.*v1\.1\.0' "$w/log/body"
  # The tags of the upstreams are written down every night, so the days have run when an entry is due.
  w=$(world)
  seen "$w" 2.0.0 model-a
  in_world "$w" sh "$LOOP" run
  grep -q '^seen ' "$w/log/finder"
  fails grep -q '^move ' "$w/log/finder"
}

# The pins are what the script found: the agent's own edits to them, and to what CI runs, are dropped.
versions_agent_keeps_pins() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 2.0.0 model-a
  touch "$w/bump"
  cat >"$w/agent-edits" <<'EOF'
echo "action actions/evil 0000000000000000000000000000000000000000 - 2026-12-12 - -" >>versions.txt
mkdir -p .github/workflows tools/evil
echo evil >.github/workflows/evil.yml
echo evil >tools/evil/package.json
echo "adapted to the new release" >docs/adapted.md
EOF
  in_world "$w" sh "$LOOP" run
  b=loop/versions-$TODAY
  git -C "$w/origin.git" ls-tree -r --name-only "$b"
  git -C "$w/origin.git" show "$b:docs/adapted.md" | grep -q adapted
  git -C "$w/origin.git" show "$b:versions.txt" | grep -q "actions/old $SHA - $TODAY"
  fails git -C "$w/origin.git" grep -q evil "$b"
}

# Nothing found: no agent is started for it, and the issue says why.
versions_stuck_reported() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 2.0.0 model-a
  touch "$w/stuck"
  in_world "$w" sh "$LOOP" run
  grep '^issue create ' "$w/log/gh" | grep -q '版の更新'
  grep -q 'actions/old.*上流に接続できなかった' "$w/log/body"
  fails grep -q 'versions.txt' "$w/log/prompts-full"
}

# What could not be found is looked for again every night, as after a night without the network. The issue comes once
# for the same reasons, and what already went out in a pull request does not go out again.
versions_stuck_retried() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 2.0.0 model-a
  touch "$w/stuck"
  in_world "$w" sh "$LOOP" run
  in_world "$w" sh "$LOOP" run
  test "$(grep -c '^move ' "$w/log/finder")" = 2
  test "$(grep -c '^issue create ' "$w/log/gh")" = 1
  rm "$w/stuck"
  touch "$w/bump"
  in_world "$w" sh "$LOOP" run
  test "$(grep -c '^pr create ' "$w/log/gh")" = 1
  in_world "$w" sh "$LOOP" run
  test "$(grep -c '^move ' "$w/log/finder")" = 3
  test "$(grep -c '^pr create ' "$w/log/gh")" = 1
}

# lock_world: print a world with a lock left in the loop's state folder, without what a run writes into it.
lock_world() {
  w=$(world)
  seen "$w" 2.0.0 model-a
  mkdir "$w/clone/.harness/loop/lock"
  echo "$w"
}

# A run that was killed, or cut by a power loss, leaves its lock: the next run takes it over.
dead_lock_taken_over() {
  # The process that held the lock is gone.
  w=$(lock_world)
  sh -c 'echo $$' >"$w/clone/.harness/loop/lock/pid"
  in_world "$w" sh "$LOOP" run 2>"$w/err"
  cat "$w/err"
  grep -q 'lock' "$w/err"
  test -s "$w/log/args"
  fails test -e "$w/clone/.harness/loop/lock"
  # After a restart, another process can have its number: it started at another time. `ps` may be closed in a sandbox.
  if [ -n "$(ps -o lstart= -p $$ 2>/dev/null)" ]; then
    w=$(lock_world)
    echo $$ >"$w/clone/.harness/loop/lock/pid"
    echo 'Thu Jan  1 00:00:00 1970' >"$w/clone/.harness/loop/lock/started"
    in_world "$w" sh "$LOOP" run
    test -s "$w/log/args"
  fi
  # A lock without a number, as an older version left it, is taken over after a day.
  w=$(lock_world)
  touch -t 202601010000 "$w/clone/.harness/loop/lock"
  in_world "$w" sh "$LOOP" run
  test -s "$w/log/args"
}

# The lock of a run that goes on is kept, and the second run starts nothing.
live_lock_kept() {
  w=$(lock_world)
  echo $$ >"$w/clone/.harness/loop/lock/pid"
  if in_world "$w" sh "$LOOP" run 2>"$w/err"; then return 1; fi
  grep -q 'another run holds' "$w/err"
  test -d "$w/clone/.harness/loop/lock"
  fails test -e "$w/log/args"
  # A lock just made, before its number is written.
  w=$(lock_world)
  if in_world "$w" sh "$LOOP" run 2>"$w/err"; then return 1; fi
  test -d "$w/clone/.harness/loop/lock"
  # A run writes its own number, that of a process that is there while its agents run.
  w=$(world)
  seen "$w" 2.0.0 model-a
  sed '$d' "$w/bin/claude" >"$w/bin/claude.new"
  {
    printf 'cp "$W/clone/.harness/loop/lock/pid" "$W/log/pid"\n'
    printf 'kill -0 "$(cat "$W/log/pid")" && touch "$W/log/alive"\n'
    sed -n '$p' "$w/bin/claude"
  } >>"$w/bin/claude.new"
  mv "$w/bin/claude.new" "$w/bin/claude"
  chmod +x "$w/bin/claude"
  in_world "$w" sh "$LOOP" run
  test -e "$w/log/alive"
  fails test -e "$w/clone/.harness/loop/lock"
}

# A lock is not taken over while the run may go on: what the killed run started is still there, or the clock was
# corrected, which moves the start time that `ps` gives. Both need `ps`, which a sandbox can close.
doubtful_lock_kept() {
  # The group of this test stands for the group of what the killed run started.
  group=$(ps -o pgid= -p $$ 2>/dev/null | tr -d ' ' || true)
  [ -n "$group" ] || return 0
  w=$(lock_world)
  sh -c 'echo $$' >"$w/clone/.harness/loop/lock/pid"
  echo "$group" >"$w/clone/.harness/loop/lock/group"
  if in_world "$w" sh "$LOOP" run; then return 1; fi
  fails test -e "$w/log/args"
  # The number can belong to another group later: after a day, the lock goes.
  touch -t 202601010000 "$w/clone/.harness/loop/lock"
  in_world "$w" sh "$LOOP" run
  test -s "$w/log/args"
  now=$(LC_ALL=C TZ=UTC ps -o lstart= -p $$)
  w=$(lock_world)
  echo $$ >"$w/clone/.harness/loop/lock/pid"
  # The same time with other seconds.
  printf '%s\n' "$now" | awk '{ sub(/:[0-9][0-9] /, (/:30 / ? ":31 " : ":30 ")); print }' >"$w/clone/.harness/loop/lock/started"
  if in_world "$w" sh "$LOOP" run; then return 1; fi
  test -d "$w/clone/.harness/loop/lock"
}

# A run that stops after its follow-up and re-measurement issues: the next run does not open them again.
reports_not_twice() {
  w=$(world)
  stale_entry "$w"
  seen "$w" 1.0.0 model-old
  echo '{"type":"result","subtype":"success","is_error":true,"api_error_status":429,"result":"You have hit your limit · resets 5am"}' >"$w/versions-out"
  if in_world "$w" sh "$LOOP" run 2>"$w/err"; then return 1; fi
  test "$(grep -c '^issue create .*追随' "$w/log/gh")" = 1
  test "$(grep -c '^issue create .*部品の測り直し' "$w/log/gh")" = 1
  rm "$w/versions-out"
  in_world "$w" sh "$LOOP" run
  test "$(grep -c '^issue create .*追随' "$w/log/gh")" = 1
  test "$(grep -c '^issue create .*部品の測り直し' "$w/log/gh")" = 1
  grep '^issue create ' "$w/log/gh" | grep -q '版の更新'
  test "$(cat "$w/clone/.harness/loop/model")" = model-a
  # A model that changes again is reported again.
  echo model-b >"$w/model"
  in_world "$w" sh "$LOOP" run
  test "$(grep -c '^issue create .*部品の測り直し' "$w/log/gh")" = 2
}

# A run stopped at the cost limit is graded as it is, and the report counts it apart from the other fails.
budget_stop_counted() {
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  printf '%s\n' ok budget ok >"$w/plan"
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report" || true
  cat "$w/report"
  grep '費用の上限' "$w/report" | grep -q "$c.default.1\` 1回"
  # A fail that is not the cost limit is not counted.
  w=$(world)
  first=$(ref "$w" refs/heads/stable)
  c=$(advance_main "$w")
  printf '%s\n' ok ng ok >"$w/plan"
  in_world "$w" sh "$EVAL" compare "$c" "$first" >"$w/report" || true
  fails grep -q '費用の上限' "$w/report"
}

it "INV-12：ループの起動コマンドは、\`loop/\` で始まるブランチと \`stable\` の参照のほかへのpushを拒否する" push_only_loop_and_stable
it "INV-12：ループの起動コマンドが開くPRは、draftであり、本文に評価の結果を含む" pr_is_draft_with_results
it "INV-12：変更の無い結果は、PRではなくissueで出る" no_change_is_issue
it "INV-12：ループのコマンドがマージするPRは、外部の固定を動かすPRだけであり、draftを外すものは無い" merges_pins_alone
it "1日1回のループの実行は、エージェントを起動する前に、外部の固定の番を済ませ、そこでマージしたmainをその夜に評価する" run_starts_with_pins
it "INV-12：\`stable\` を進めるコマンドは、評価に合格した記録の無いコミットを拒否する" advance_needs_pass
it "mainの新しいコミットが評価に合格したとき、\`stable\` がそのコミットへ進む" stable_follows_passing_main
it "Claude Codeの版が前回の実行と違うとき、追随のループが評価を始める" follow_on_new_version
it "追随のループの報告は、確かめた版が今の版より古い前提の一覧を含む" follow_lists_old_assumptions
it "モデルが前回の実行と違うとき、部品の測り直しが、部品を1つずつ外した結果を出す" remeasure_on_new_model
it "版の一覧の確かめた日付が90日より古い項目を、外部のスキルとプラグインを除いて、版の更新のループが挙げる" stale_versions_listed
it "版の更新のエージェントへの依頼は、出て7日たっていない版を採らず、npmが連れてくるパッケージも同じだけ待つ条件を持つ" versions_agent_waits
it "ループのエージェントの起動は、gitとGitHubの認証情報を渡さず、1回の費用の上限を付ける" agent_without_credentials
it "ループのエージェントの起動は、使える道具を名前で渡し、権限のモードに頼らない" agent_tools_listed
it "ループのエージェントの設定は、作業フォルダーの外の読み取りを拒否し、gitとGitHubのCLIの向け先の変数を持つ" agent_settings_hide_config
it "ループのエージェントの設定は、所有者のclaude.aiのコネクターを読み込ませず、MCPの道具をすべて拒否する" agent_without_mcp_tools
it "ループの起動の環境に、APIキーの変数が無い" no_api_key
it "所有者の指定がある部品は、退役の提案に出ない" kept_part_not_proposed
it "所有者の指定がある部品も評価され、結果が報告に出る" kept_part_still_measured
it "評価は同じ課題を3回実行し、ぶれの幅より小さい差を「差なし」と報告する" three_runs_and_noise
it "どの課題にもぶれの幅を超える悪化が無いとき、評価はそのコミットを合格と記録する" pass_recorded
it "評価は、エージェントの起動ごとに、費用と時間とモデルを記録に1行残す" cost_logged_per_start
it "評価の報告は、使った実行の費用と時間の合計を1行で出す" cost_total_in_report
it "費用を読めない起動は、記録に「-」で残り、評価は続く" cost_unreadable_is_logged
it "評価は、不合格の回の作業フォルダーと、エージェントの出力と、採点の出力を残す" failed_run_is_kept
it "評価は、合格した回の作業フォルダーを残さない" passed_run_is_not_kept
it "エージェントの起動がAPIの誤りで終わったとき、評価はその実行の組と合否を記録しない" api_error_not_scored
it "評価がAPIの誤りで測れなかったとき、ループは \`stable\` を進めず、理由を出力して失敗で終わる" api_error_stops_loop
it "版の更新のループの評価がAPIの誤りで測れなかったとき、PRを開かず、次の実行でやり直す" api_error_opens_no_pr
it "評価の報告の、課題のリポジトリに無い課題の一覧は、所有者の指定がある部品のセンサーを数えない" missing_task_of_kept_part_not_listed
it "手で頼む評価は、指定したプラグインを評価するコミットの部品に足して別の記録に残し、1日1回の実行はその指定を使わない" eval_with_extra_plugin
it "評価は、エージェントに、プラグインのフォルダーと、ユーザー層が入れた道具のフォルダーを作業フォルダーとして足す" eval_adds_plugin_and_tools
it "INV-08：ループのエージェントに足したフォルダーは、設定が編集を拒否する" agent_added_dirs_read_only
it "ループのエージェントの起動は、USKN_LOOP_MODEL があるときだけ、そのモデルを指定する" agent_model_named
it "ループのエージェントの起動は、effortを必ず指定し、既定は medium である" agent_effort_named
it "評価の記録の鍵はeffortを持ち、effortの無い記録は medium の記録として読む" eval_key_has_effort
it "部品の測り直しは、センサーがテストだけの部品を外して測らず、測れない部品として別に並べる" remeasure_lists_unmeasurable
it "部品の測り直しは、プラグインを丸ごと外した対照を1組測り、退役の提案に出さない" remeasure_has_plugin_control
it "評価の報告は、課題ごとと合計の費用と時間を、ぶれの幅を超えたときだけ増か減と書き、合否を変えない" cost_compared_in_report
it "費用か時間を読めない起動がある組は、比べずにそう書く" cost_unread_not_compared
it "部品の測り直しの報告は、部品ごとの費用と時間の判定を出す" remeasure_shows_cost
it "部品を外した実行がAPIの誤りで測れなかったとき、部品の測り直しは止まり、その部品を提案に出さない" remeasure_stops_on_api_error
it "追随のループは、前回の版の同じeffortの記録と比べる" follow_reads_same_effort
it "ほかのeffortの評価は、medium の合否を読まず、書き換えもしない" compare_result_per_effort
it "スキルが呼ばれるかの試験のコマンドは、コミットのプラグインで各依頼を1回、対照なしで、公開せずに回し、依頼ごとに1行で出す" skill_trigger_command
it "モデルが前回の実行と違うとき、部品の測り直しの報告が、スキルが呼ばれるかの試験の結果を含む" skill_trigger_on_new_model
it "stable のスキルの説明文が変わったとき、スキルが呼ばれるかの試験が走り、issueで出る" skill_trigger_on_new_description
it "モデルが前回の実行と違うとき、追随の報告が2つの監査の結果を含み、監査の起動は編集できない" audits_on_new_model
it "監査の結果が個人のホームフォルダーを指すとき、追随の報告はその本文を載せない" audit_keeps_home_out
it "メールアドレスの形をした名前のホームフォルダーを監査の結果が指すときも、追随の報告はその本文を載せない" audit_keeps_address_home_out
it "監査の結果がメールアドレスを含むとき、追随の報告はその文字列を伏せて、残りの本文を載せる" audit_hides_addresses
it "スキルが呼ばれるかの試験の起動がAPIの誤りで終わったとき、どの依頼も採点せず、測れなかったと書く" skill_trigger_api_error_unmeasured
it "監査の結果が長いときは、issueに収まるように切り、切ったことを書く" audit_cut_is_marked
it "モデルを確かめる起動がAPIの誤りで終わったとき、ループはその誤りと返事をログに書き、出力を残す" probe_limit_logged
it "版の更新のエージェントがAPIの誤りで終わったとき、issueもPRも出さず、次の実行でやり直す" versions_agent_limit_retried
it "版の更新のエージェントが費用の上限で止まったとき、報告にそう書く" versions_agent_budget_noted
it "監査が途中で止まったとき、追随の報告は、結果が無かったとは書かず、止まった理由を書く" audit_stop_noted
it "版の更新のエージェントに、調べられなかった項目と理由を答えさせ、その返事をループの端末に残し、報告には場所だけを書く" versions_agent_answer_kept
it "版の更新は、新しい版をエージェントの外で調べ、見つけた版をエージェントと報告に渡し、上流のタグを毎晩記録する" versions_found_outside
it "版の更新のPRの固定は、エージェントの外で調べた値のままで、エージェントが固定とCIに加えた変更を含まない" versions_agent_keeps_pins
it "版の更新で新しい版を1つも調べられなかったとき、エージェントを起動せず、理由をissueで出す" versions_stuck_reported
it "調べられなかった項目は毎晩調べ直し、同じ理由のissueは1回だけ開き、PRに出した項目は二度出さない" versions_stuck_retried
it "止まった実行が残したロックを、次の実行が外して動く" dead_lock_taken_over
it "動いている実行のロックは残し、2つ目の実行は何も起動せずに終わる" live_lock_kept
it "止まった実行が起動した物が残る間と、時計が少し直された後は、ロックを外さない" doubtful_lock_kept
it "夜の途中で止まった実行の後も、追随と部品の測り直しのissueを二重に開かない" reports_not_twice
it "評価の報告は、費用の上限で止まった起動を、ほかの不合格と分けて数える" budget_stop_counted
finish
