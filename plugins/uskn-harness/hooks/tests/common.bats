#!/usr/bin/env bats
# Tests for hooks/scripts/lib/common.sh helpers (with_timeout: spec verify-gate and textlint-hook, the time caps).
LIB="$BATS_TEST_DIRNAME/../scripts/lib/common.sh"
refute() { ! "$@"; }

# path_without <cmd>...: a directory of links to everything on PATH except the named commands (first match wins)
path_without() {
  local farm="$BATS_TEST_TMPDIR/farm" d x
  mkdir -p "$farm"
  local IFS=:
  for d in $PATH; do [ -d "$d" ] && ln -s "$d"/* "$farm"/ 2>/dev/null; done
  for x in "$@"; do rm -f "$farm/$x"; done
  printf '%s' "$farm"
}
gone() { # <pid>: the process has exited (a zombie counts as gone once reaped; wait up to 3s)
  local i
  for i in 1 2 3 4 5 6; do kill -0 "$1" 2>/dev/null || return 0; sleep 0.5; done
  return 1
}

@test "with_timeout without timeout and gtimeout: perl caps the command, exits 124, and stops what it started" {
  P="$(path_without timeout gtimeout)"
  [ ! -e "$P/timeout" ]; [ -x "$P/perl" ]
  start="$(date +%s)"
  PATH="$P" run bash -c ". '$LIB'; with_timeout 1 bash -c 'sleep 30 & echo \$! > \"$BATS_TEST_TMPDIR/child\"; sleep 30'"
  [ "$status" -eq 124 ]
  [ $(( $(date +%s) - start )) -lt 10 ]
  gone "$(cat "$BATS_TEST_TMPDIR/child")"
}

@test "with_timeout: a command that finishes in time keeps its output and exit status, on every path" {
  run bash -c ". '$LIB'; with_timeout 5 bash -c 'echo hi; exit 3'"
  [ "$status" -eq 3 ]; [ "$output" = hi ]
  P="$(path_without timeout gtimeout)"
  PATH="$P" run bash -c ". '$LIB'; with_timeout 5 bash -c 'echo hi; exit 3'"
  [ "$status" -eq 3 ]; [ "$output" = hi ]
}

@test "with_timeout uses gtimeout when GNU timeout is missing" {
  P="$(path_without timeout gtimeout)"
  mkdir -p "$BATS_TEST_TMPDIR/g"
  printf '#!/usr/bin/env bash\necho "gtimeout $*" >> "%s/g.log"\nshift; exec "$@"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/g/gtimeout"
  chmod +x "$BATS_TEST_TMPDIR/g/gtimeout"
  PATH="$BATS_TEST_TMPDIR/g:$P" run bash -c ". '$LIB'; with_timeout 7 true"
  [ "$status" -eq 0 ]
  grep -q "gtimeout 7 true" "$BATS_TEST_TMPDIR/g.log"
}

# ---- roots (spec: write-guard, bash-guard: the two roots; textlint-hook, terminology-guard: the cwd git root)
repo() { mkdir -p "$1"; git -C "$1" init -q -b main; }
# worktree <repo> <path>: a linked worktree of the repo (git worktree add needs a commit to start from)
worktree() {
  git -C "$1" -c user.name=t -c user.email=t@x commit -q --allow-empty -m init
  git -C "$1" worktree add -q -b "wt$RANDOM" "$2"
}

@test "project_roots: a worktree of the session repository adds the cwd's git root, one per line" {
  repo "$BATS_TEST_TMPDIR/a"; worktree "$BATS_TEST_TMPDIR/a" "$BATS_TEST_TMPDIR/a-wt"; mkdir -p "$BATS_TEST_TMPDIR/a-wt/src"
  CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/a" run bash -c ". '$LIB'; project_roots '$BATS_TEST_TMPDIR/a-wt/src'"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$(realpath "$BATS_TEST_TMPDIR/a")" ]
  [ "${lines[1]}" = "$(realpath "$BATS_TEST_TMPDIR/a-wt")" ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "project_roots: a checkout of another repository adds nothing, wherever it lives" {
  repo "$BATS_TEST_TMPDIR/a"; repo "$BATS_TEST_TMPDIR/b"; repo "$BATS_TEST_TMPDIR/a/.claude/worktrees/c"
  CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/a" run bash -c ". '$LIB'; project_roots '$BATS_TEST_TMPDIR/b'"
  [ "$output" = "$(realpath "$BATS_TEST_TMPDIR/a")" ]
  CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/a" run bash -c ". '$LIB'; project_roots '$BATS_TEST_TMPDIR/a/.claude/worktrees/c'"
  [ "$output" = "$(realpath "$BATS_TEST_TMPDIR/a")" ]
}

@test "project_roots: a session root outside git cannot vouch for the cwd's repository" {
  mkdir -p "$BATS_TEST_TMPDIR/plain"; repo "$BATS_TEST_TMPDIR/b"
  CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/plain" run bash -c ". '$LIB'; project_roots '$BATS_TEST_TMPDIR/b'"
  [ "$output" = "$(realpath "$BATS_TEST_TMPDIR/plain")" ]
}

@test "project_roots: the same root once; no git and no CLAUDE_PROJECT_DIR gives cwd" {
  repo "$BATS_TEST_TMPDIR/a"; mkdir -p "$BATS_TEST_TMPDIR/a/src" "$BATS_TEST_TMPDIR/plain"
  CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/a" run bash -c ". '$LIB'; project_roots '$BATS_TEST_TMPDIR/a/src'"
  [ "$output" = "$(realpath "$BATS_TEST_TMPDIR/a")" ]
  run env -u CLAUDE_PROJECT_DIR bash -c ". '$LIB'; project_roots '$BATS_TEST_TMPDIR/plain'"
  [ "$output" = "$(realpath "$BATS_TEST_TMPDIR/plain")" ]
}

@test "work_root: the git root of cwd, whatever CLAUDE_PROJECT_DIR says; else cwd" {
  repo "$BATS_TEST_TMPDIR/a"; repo "$BATS_TEST_TMPDIR/a-wt"; mkdir -p "$BATS_TEST_TMPDIR/a-wt/src" "$BATS_TEST_TMPDIR/plain"
  CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/a" run bash -c ". '$LIB'; work_root '$BATS_TEST_TMPDIR/a-wt/src'"
  [ "$output" = "$(realpath "$BATS_TEST_TMPDIR/a-wt")" ]
  run bash -c ". '$LIB'; work_root '$BATS_TEST_TMPDIR/plain'"
  [ "$output" = "$(realpath "$BATS_TEST_TMPDIR/plain")" ]
}

@test "path_allowed: inside any of the roots given one per line" {
  mkdir -p "$BATS_TEST_TMPDIR/a" "$BATS_TEST_TMPDIR/b" "$BATS_TEST_TMPDIR/c"
  roots="$BATS_TEST_TMPDIR/a
$BATS_TEST_TMPDIR/b"
  export USKN_GUARD_ALLOW_DIRS="" USKN_STATE_DIR="$BATS_TEST_TMPDIR/state"
  run bash -c ". '$LIB'; path_allowed '$BATS_TEST_TMPDIR/a/x' \"\$0\" sid" "$roots"; [ "$status" -eq 0 ]
  run bash -c ". '$LIB'; path_allowed '$BATS_TEST_TMPDIR/b/y' \"\$0\" sid" "$roots"; [ "$status" -eq 0 ]
  run bash -c ". '$LIB'; path_allowed '$BATS_TEST_TMPDIR/c/z' \"\$0\" sid" "$roots"; [ "$status" -eq 1 ]
}

# ---- tree_fingerprint and the sandbox's placeholders (spec: session-baseline)
fp_repo() {
  export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@x GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@x
  R="$BATS_TEST_TMPDIR/repo"; mkdir -p "$R/docs"; echo a > "$R/README.md"
  ( cd "$R" && git init -q -b main && git add -A && git commit -qm init )
}
fp() { bash -c ". '$LIB'; tree_fingerprint '$R'"; }

@test "tree_fingerprint ignores the placeholders: a 0-byte top-level .bashrc and .claude/agents" {
  fp_repo
  before="$(fp)"
  : > "$R/.bashrc"; mkdir -p "$R/.claude"; : > "$R/.claude/agents"
  [ "$(fp)" = "$before" ]
}

@test "tree_fingerprint counts a top-level dotfile with content and a 0-byte file deeper down" {
  fp_repo
  before="$(fp)"
  echo 'export A=1' > "$R/.envrc"
  [ "$(fp)" != "$before" ] || false
  rm "$R/.envrc"
  [ "$(fp)" = "$before" ]
  : > "$R/docs/.keep"
  [ "$(fp)" != "$before" ] || false
}

@test "untracked_files lists untracked files without the placeholders" {
  fp_repo
  : > "$R/.bashrc"; mkdir -p "$R/.claude/commands"; : > "$R/.claude/agents"; : > "$R/.claude/commands/x.md"
  echo x > "$R/.envrc"; : > "$R/docs/.keep"
  run bash -c ". '$LIB'; untracked_files '$R' | tr '\0' '\n' | LC_ALL=C sort"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '.claude/commands/x.md\n.envrc\ndocs/.keep')" ]
}

# ---- the environment marker (spec: environment-kind). environment_read <checkout> sets ENV_KIND (admin | confined),
# ENV_TOOLS, ENV_SECRETS, and ENV_MARKER (none | ok | invalid). Without an argument it reads the checkout five levels
# above lib/common.sh, whatever USKN_HARNESS_DIR says.
envread() { bash -c ". '$LIB'; environment_read \"\$1\"; printf '%s|%s|%s|%s\n' \"\$ENV_KIND\" \"\$ENV_TOOLS\" \"\$ENV_SECRETS\" \"\$ENV_MARKER\"" _ "$1"; }

@test "environment_read: no marker is the admin environment" {
  mkdir -p "$BATS_TEST_TMPDIR/co"
  run envread "$BATS_TEST_TMPDIR/co"
  [ "$status" -eq 0 ]
  [ "$output" = "admin|||none" ]
}

@test "environment_read: kind=confined with tools and secrets, comments and blank lines skipped, no final newline" {
  mkdir -p "$BATS_TEST_TMPDIR/co"
  printf '# set by the machine base\n\nkind=confined\ntools=/opt/shared\nsecrets=/Users/agent/secrets' > "$BATS_TEST_TMPDIR/co/.uskn-environment"
  run envread "$BATS_TEST_TMPDIR/co"
  [ "$output" = "confined|/opt/shared|/Users/agent/secrets|ok" ]
}

@test "environment_read: a wrong kind, a missing kind, or an unreadable marker is the confined environment" {
  mkdir -p "$BATS_TEST_TMPDIR/co"
  printf 'kind=confind\ntools=/opt/shared\n' > "$BATS_TEST_TMPDIR/co/.uskn-environment"
  run envread "$BATS_TEST_TMPDIR/co"
  [ "$output" = "confined|/opt/shared||invalid" ]
  printf 'tools=/opt/shared\n' > "$BATS_TEST_TMPDIR/co/.uskn-environment"
  run envread "$BATS_TEST_TMPDIR/co"
  [ "$output" = "confined|/opt/shared||invalid" ]
  printf 'kind=admin\n' > "$BATS_TEST_TMPDIR/co/.uskn-environment"
  run envread "$BATS_TEST_TMPDIR/co"
  [ "$output" = "confined|||invalid" ]
  rm "$BATS_TEST_TMPDIR/co/.uskn-environment"; mkdir "$BATS_TEST_TMPDIR/co/.uskn-environment"
  run envread "$BATS_TEST_TMPDIR/co"
  [ "$output" = "confined|||invalid" ]
}

@test "environment_read: a marker that cannot be read is the confined environment" {
  [ "$(id -u)" -ne 0 ] || skip "root reads every file"
  mkdir -p "$BATS_TEST_TMPDIR/co"
  printf 'kind=confined\n' > "$BATS_TEST_TMPDIR/co/.uskn-environment"; chmod 000 "$BATS_TEST_TMPDIR/co/.uskn-environment"
  run envread "$BATS_TEST_TMPDIR/co"
  chmod 600 "$BATS_TEST_TMPDIR/co/.uskn-environment"
  [ "$output" = "confined|||invalid" ]
}

# fake_checkout: a copy of the plugin at plugins/uskn-harness of a checkout of its own, as the hooks find it
fake_checkout() {
  CO="$BATS_TEST_TMPDIR/checkout"; mkdir -p "$CO/plugins"
  cp -R "$BATS_TEST_DIRNAME/../.." "$CO/plugins/uskn-harness"
  CLIB="$CO/plugins/uskn-harness/hooks/scripts/lib/common.sh"
}

@test "environment_read without an argument reads the checkout of the plugin, not USKN_HARNESS_DIR" {
  fake_checkout
  printf 'kind=confined\ntools=/opt/shared\n' > "$CO/.uskn-environment"
  mkdir -p "$BATS_TEST_TMPDIR/elsewhere"
  run env USKN_HARNESS_DIR="$BATS_TEST_TMPDIR/elsewhere" bash -c ". '$CLIB'; environment_read; echo \"\$ENV_KIND|\$ENV_TOOLS\""
  [ "$output" = "confined|/opt/shared" ]
}

# ---- the confined environment's hook PATH and rules (spec: confined-hook-sandbox). A fake sandbox-exec first on PATH
# logs its arguments and runs the command after its options; USKN_HARNESS_OS stands in for uname -s.
fake_sandbox() {
  SBLOG="$BATS_TEST_TMPDIR/sandbox-exec.log"; mkdir -p "$BATS_TEST_TMPDIR/sbx"
  cat > "$BATS_TEST_TMPDIR/sbx/sandbox-exec" <<SB
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$SBLOG"
while [ \$# -gt 0 ]; do case "\$1" in -f | -D | -p) shift 2 ;; *) break ;; esac; done
exec "\$@"
SB
  chmod +x "$BATS_TEST_TMPDIR/sbx/sandbox-exec"
}
confined_checkout() { # [secrets]: a fake checkout with a confined marker and a tools dir
  fake_checkout; fake_sandbox
  TOOLS="$BATS_TEST_TMPDIR/tools"; mkdir -p "$TOOLS/bin"
  printf 'kind=confined\ntools=%s\n' "$TOOLS" > "$CO/.uskn-environment"
  [ -z "${1:-}" ] || printf 'secrets=%s\n' "$1" >> "$CO/.uskn-environment"
  RULES="$(cd "$CO" && pwd -P)/plugins/uskn-harness/hooks/scripts/lib/confined.sb"
}

@test "hook_path: the confined environment adds the shared tools' bin/ only, nothing under the home" {
  confined_checkout
  run env HOME="$BATS_TEST_TMPDIR/h" PATH="/usr/bin:/bin" bash -c ". '$CLIB'; hook_path"
  [ "$status" -eq 0 ]
  [ "$output" = "$TOOLS/bin:/usr/bin:/bin" ]
}

@test "hook_path: the admin environment puts the mise shims and ~/.local/bin first, as before" {
  fake_checkout
  run env HOME="$BATS_TEST_TMPDIR/h" PATH="/usr/bin:/bin" bash -c ". '$CLIB'; hook_path"
  [ "$output" = "$BATS_TEST_TMPDIR/h/.local/share/mise/shims:$BATS_TEST_TMPDIR/h/.local/bin:/usr/bin:/bin" ]
}

# sbenv: a home and a temp dir of the test's own, and the -D words run_prefix passes for them and the root <dir>
sbenv() {
  export HOME="$BATS_TEST_TMPDIR/h" TMPDIR="$BATS_TEST_TMPDIR/t/"; mkdir -p "$HOME" "$TMPDIR"
  D_BASE="-D ROOT=$(cd "$1" && pwd -P) -D HOME=$(cd "$HOME" && pwd -P) -D TMP=$(cd "$TMPDIR" && pwd -P)"
}

@test "confined_run on macOS runs the command under sandbox-exec with the rules file, ROOT, HOME, TMP, and SECRETS" {
  confined_checkout "$BATS_TEST_TMPDIR/secrets"
  [ -f "$BATS_TEST_DIRNAME/../scripts/lib/confined.sb" ]
  mkdir -p "$BATS_TEST_TMPDIR/plain"; sbenv "$BATS_TEST_TMPDIR/plain"
  run env USKN_HARNESS_OS=Darwin PATH="$BATS_TEST_TMPDIR/sbx:$PATH" bash -c ". '$CLIB'; confined_run '$BATS_TEST_TMPDIR/plain' echo hi there; echo rc=\$?"
  [ "${lines[0]}" = "hi there" ]
  [ "${lines[1]}" = "rc=0" ]
  grep -qxF -- "-f $RULES $D_BASE -D SECRETS=$BATS_TEST_TMPDIR/secrets echo hi there" "$SBLOG"
}

@test "confined_run without secrets in the marker leaves SECRETS out, and keeps the exit status" {
  confined_checkout
  mkdir -p "$BATS_TEST_TMPDIR/plain"; sbenv "$BATS_TEST_TMPDIR/plain"
  run env USKN_HARNESS_OS=Darwin PATH="$BATS_TEST_TMPDIR/sbx:$PATH" bash -c ". '$CLIB'; confined_run '$BATS_TEST_TMPDIR/plain' bash -c 'exit 3'; echo rc=\$?"
  [ "$output" = "rc=3" ]
  grep -qxF -- "-f $RULES $D_BASE bash -c exit 3" "$SBLOG"
  refute grep -q "SECRETS=" "$SBLOG"
}

@test "run_prefix passes GITDIR for a worktree, found by a git that itself runs under the rules with ROOT only" {
  confined_checkout
  repo "$BATS_TEST_TMPDIR/a"; worktree "$BATS_TEST_TMPDIR/a" "$BATS_TEST_TMPDIR/a-wt"
  sbenv "$BATS_TEST_TMPDIR/a-wt"
  G="$(cd "$BATS_TEST_TMPDIR/a/.git" && pwd -P)"
  run env USKN_HARNESS_OS=Darwin PATH="$BATS_TEST_TMPDIR/sbx:$PATH" bash -c ". '$CLIB'; run_prefix '$BATS_TEST_TMPDIR/a-wt'; printf '%s\n' \"\${RUN_PREFIX[*]}\""
  [ "$status" -eq 0 ]
  [ "$output" = "sandbox-exec -f $RULES $D_BASE -D GITDIR=$G" ]
  grep -qE -- "^-f $RULES $D_BASE git -C .*/a-wt rev-parse --path-format=absolute --git-common-dir" "$SBLOG"
}

@test "run_prefix in the admin environment leaves RUN_PREFIX empty and runs nothing" {
  fake_checkout; fake_sandbox
  run env USKN_HARNESS_OS=Darwin PATH="$BATS_TEST_TMPDIR/sbx:$PATH" bash -c ". '$CLIB'; run_prefix '$BATS_TEST_TMPDIR'; echo \"n=\${#RUN_PREFIX[@]}\""
  [ "$output" = "n=0" ]
  [ ! -e "$SBLOG" ]
}

@test "confined_run returns 125 without running the command on another OS or without sandbox-exec" {
  confined_checkout
  run env USKN_HARNESS_OS=Linux PATH="$BATS_TEST_TMPDIR/sbx:$PATH" bash -c ". '$CLIB'; confined_run '$BATS_TEST_TMPDIR' touch '$BATS_TEST_TMPDIR/ran'; echo rc=\$?"
  [ "$output" = "rc=125" ]
  [ ! -e "$BATS_TEST_TMPDIR/ran" ]; [ ! -e "$SBLOG" ]
  P="$(path_without sandbox-exec)"
  run env USKN_HARNESS_OS=Darwin PATH="$P" bash -c ". '$CLIB'; confined_run '$BATS_TEST_TMPDIR' touch '$BATS_TEST_TMPDIR/ran'; echo rc=\$?"
  [ "$output" = "rc=125" ]
  [ ! -e "$BATS_TEST_TMPDIR/ran" ]
}

@test "confined_run in the admin environment runs the command directly" {
  fake_checkout; fake_sandbox
  run env USKN_HARNESS_OS=Linux PATH="$BATS_TEST_TMPDIR/sbx:$PATH" bash -c ". '$CLIB'; confined_run '$BATS_TEST_TMPDIR' echo direct"
  [ "$output" = direct ]
  [ ! -e "$SBLOG" ]
}

@test "tree_fingerprint runs its git under the rules in the confined environment" {
  fp_repo; confined_checkout
  expected="$(fp)"; sbenv "$R"
  run env USKN_HARNESS_OS=Darwin PATH="$BATS_TEST_TMPDIR/sbx:$PATH" bash -c ". '$CLIB'; tree_fingerprint '$R'"
  [ "$status" -eq 0 ]; [ -n "$output" ]
  [ "$output" = "$expected" ]
  grep -qF -- "-f $RULES $D_BASE -D GITDIR=$(cd "$R/.git" && pwd -P) git -C $R status" "$SBLOG"
  grep -qF -- "-f $RULES $D_BASE -D GITDIR=$(cd "$R/.git" && pwd -P) git -C $R diff HEAD" "$SBLOG"
  grep -qF -- "-f $RULES $D_BASE -D GITDIR=$(cd "$R/.git" && pwd -P) git -C $R ls-files" "$SBLOG"
}

# ---- the rules themselves (spec: confined-hook-sandbox, the writes). These run the real sandbox-exec on
# lib/confined.sb, so they need macOS with sandbox-exec. Every place lives in the test's own directory: ROOT, HOME,
# TMP, GITDIR, and SECRETS are given as -D values, so nothing outside it is written.
real_rules() {
  [ "$(uname -s)" = Darwin ] || skip "the rules need macOS"
  command -v sandbox-exec >/dev/null 2>&1 || skip "no sandbox-exec"
  SB="$(cd "$BATS_TEST_DIRNAME/../scripts/lib" && pwd -P)/confined.sb"
  T="$(cd "$BATS_TEST_TMPDIR" && pwd -P)"
  case "$T" in /private/tmp/*) skip "the test directory is under /private/tmp, which the rules always allow" ;; esac
  SROOT="$T/root" SHOME="$T/home" STMP="$T/tmp"
  mkdir -p "$SROOT" "$SHOME/.claude" "$STMP"
  echo '{}' > "$SHOME/.claude/settings.json"
}
# in_rules [-D NAME=value]... -- <command...>: run a command under the rules with ROOT, HOME, and TMP
in_rules() {
  local defs=()
  while [ $# -gt 0 ] && [ "$1" != -- ]; do defs+=("$1"); shift; done
  shift
  sandbox-exec -f "$SB" -D "ROOT=$SROOT" -D "HOME=$SHOME" -D "TMP=$STMP" ${defs[@]+"${defs[@]}"} "$@"
}

@test "the rules allow writes under ROOT and under TMP" {
  real_rules
  run in_rules -- touch "$SROOT/made"
  [ "$status" -eq 0 ]; [ -f "$SROOT/made" ]
  run in_rules -- touch "$STMP/made"
  [ "$status" -eq 0 ]; [ -f "$STMP/made" ]
}

@test "the rules deny writes elsewhere: ~/.claude/settings.json under HOME stays as it was" {
  real_rules
  run in_rules -- bash -c "echo '{\"x\":1}' > '$SHOME/.claude/settings.json'"
  [ "$status" -ne 0 ]
  [ "$(cat "$SHOME/.claude/settings.json")" = '{}' ]
  run in_rules -- touch "$T/outside"
  [ "$status" -ne 0 ]; [ ! -e "$T/outside" ]
}

@test "the rules allow writes under GITDIR when it is given, and not otherwise" {
  real_rules
  mkdir -p "$T/shared.git"
  run in_rules -- touch "$T/shared.git/x"
  [ "$status" -ne 0 ]; [ ! -e "$T/shared.git/x" ]
  run in_rules -D "GITDIR=$T/shared.git" -- touch "$T/shared.git/x"
  [ "$status" -eq 0 ]; [ -f "$T/shared.git/x" ]
}

@test "the rules deny writes under SECRETS even inside ROOT" {
  real_rules
  mkdir -p "$SROOT/secrets"
  run in_rules -D "SECRETS=$SROOT/secrets" -- touch "$SROOT/secrets/x"
  [ "$status" -ne 0 ]; [ ! -e "$SROOT/secrets/x" ]
  run in_rules -D "SECRETS=$SROOT/secrets" -- touch "$SROOT/y"
  [ "$status" -eq 0 ]
}

@test "the rules allow the caches under HOME and /dev/null" {
  real_rules
  mkdir -p "$SHOME/.cache" "$SHOME/.npm" "$SHOME/Library/Caches"
  run in_rules -- bash -c "touch '$SHOME/.cache/a' '$SHOME/.npm/a' '$SHOME/Library/Caches/a' && echo hi > /dev/null"
  [ "$status" -eq 0 ]
  run in_rules -- touch "$SHOME/.local-x"
  [ "$status" -ne 0 ]
}

@test "confined_run under the real rules: git in a worktree outside the repository writes to the shared .git, and the home stays closed" {
  real_rules; fake_checkout
  printf 'kind=confined\n' > "$CO/.uskn-environment"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@x GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@x
  repo "$T/a"; worktree "$T/a" "$T/a-wt"
  export HOME="$SHOME" TMPDIR="$STMP/"
  run bash -c ". '$CLIB'; confined_run '$T/a-wt' git -C '$T/a-wt' commit -q --allow-empty -m in-rules"
  [ "$status" -eq 0 ]
  [ "$(git -C "$T/a-wt" log -1 --format=%s)" = in-rules ]
  run bash -c ". '$CLIB'; confined_run '$T/a-wt' bash -c 'echo x > \"\$HOME/.claude/settings.json\"'"
  [ "$status" -ne 0 ]
  [ "$(cat "$SHOME/.claude/settings.json")" = '{}' ]
}
