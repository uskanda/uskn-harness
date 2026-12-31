#!/bin/sh
# INV-08 and INV-09: the sandbox tiers `dev` and `untrusted`, the `untrusted` launcher, and the settings the
# harness ships. These tests read the settings; build/README.md「確かめること」checks that Claude Code obeys them.
# The tests write small shell scripts and settings rules, so `$` and `~` inside single quotes are meant literally.
# shellcheck disable=SC2016,SC2088
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
# shellcheck source=tests/json-lib.sh
. "$(dirname "$0")/json-lib.sh"

DEV="$ROOT/tiers/dev/settings.json"
UNTRUSTED="$ROOT/tiers/untrusted/settings.json"
PROTECTED="$ROOT/templates/product/.claude/settings.json"
HOOK="$ROOT/templates/product/.githooks/pre-push"
UNPROTECTED_HOOK="$ROOT/templates/product-unprotected/.githooks/pre-push"
TIERS="$DEV $UNTRUSTED"
SHIPPED="$DEV $UNTRUSTED $PROTECTED $ROOT/.claude/settings.json"
# The settings `install` puts in the user layer: the common `dev` settings and every host's settings over them.
USER_LAYER=$DEV
for _h in "$ROOT"/hosts/*/settings.json; do USER_LAYER="$USER_LAYER $_h"; done

# bash_denied SETTINGS COMMAND: COMMAND matches a Bash deny rule (a rule's `*` matches any text, as a shell glob does).
bash_denied() {
  json_values "$1" 'permissions.deny[]' | sed -n 's/^Bash(\(.*\))$/\1/p' | {
    while IFS= read -r _pat; do
      # shellcheck disable=SC2254
      case $2 in $_pat) exit 0 ;; esac
    done
    exit 1
  }
}

no_write_grants() {
  for s in $TIERS; do
    test -f "$s"
    json_has "$s" sandbox.enabled true
    json_has "$s" sandbox.failIfUnavailable true
    fails json_has "$s" sandbox.filesystem.disabled true
    test -z "$(json_values "$s" sandbox.filesystem.allowWrite[])"
    test -z "$(json_values "$s" permissions.allow[] | grep -E '^(Edit|Write|NotebookEdit)(\(|$)')"
  done
}

edit_tools_stay_inside() {
  for s in $TIERS; do
    json_has "$s" permissions.blockWritesOutsideWorkingDirectories true
  done
}

no_lasting_directories() {
  for s in $SHIPPED; do
    test -f "$s"
    if json_paths "$s" | grep -q 'additionalDirectories'; then
      echo "additionalDirectories in $s"
      return 1
    fi
  done
}

settings_edits_denied() {
  for s in $SHIPPED; do
    for rule in 'Edit(./.claude/settings.json)' 'Edit(./.claude/settings.local.json)' \
      'Edit(~/.claude/settings.json)' 'Edit(~/.claude/settings.local.json)'; do
      json_has "$s" 'permissions.deny[]' "$rule" || { echo "$s lacks $rule"; return 1; }
    done
  done
}

install_init_denied() {
  for s in $SHIPPED; do
    bash_denied "$s" "uskn-harness install"
    bash_denied "$s" "uskn-harness install --adopt"
    bash_denied "$s" "uskn-harness init"
    bash_denied "$s" "./bin/uskn-harness init"
    bash_denied "$s" "sh ~/src/uskn-harness/bin/uskn-harness install --dry-run"
    fails bash_denied "$s" "uskn-harness doctor"
    fails bash_denied "$s" "uskn-harness untrusted"
  done
}

trust_denied() {
  for s in $SHIPPED; do
    bash_denied "$s" "uskn-harness trust mine"
    bash_denied "$s" "sh ~/src/uskn-harness/bin/uskn-harness trust pstack@cursor-plugins"
    fails bash_denied "$s" "uskn-harness doctor --counts"
  done
}

update_denied() {
  for s in $SHIPPED; do
    bash_denied "$s" "uskn-harness update"
    bash_denied "$s" "sh ~/.local/share/uskn-harness/bin/uskn-harness update --yes"
  done
}

trust_record_edits_denied() {
  for s in $SHIPPED; do
    json_has "$s" 'permissions.deny[]' 'Edit(~/.claude/uskn-harness/**)' || { echo "$s lets the agent edit the records"; return 1; }
  done
}

# A rerun outside the sandbox goes through the permission mode the person chose: no ask rule puts a prompt on every
# one of them, and the escape hatch stays open.
dev_unsandboxed_retry_follows_mode() {
  test -z "$(json_values "$DEV" 'permissions.ask[]')"
  fails json_has "$DEV" sandbox.allowUnsandboxedCommands false
}

dev_network_open() {
  json_has "$DEV" 'permissions.allow[]' 'WebFetch(domain:*)'
  fails json_has "$DEV" sandbox.network.strictAllowlist true
  test -z "$(json_values "$DEV" sandbox.network.deniedDomains[])"
}

dev_local_binding() {
  json_has "$DEV" sandbox.network.allowLocalBinding true
}

# fake_claude DIR: a `claude` on DIR that writes its arguments, one per line, to DIR/args and its environment to DIR/env.
fake_claude() {
  printf '%s\n' '#!/bin/sh' 'd=$(dirname "$0")' 'printf "%s\n" "$@" >"$d/args"' 'env >"$d/env"' >"$1/claude"
  chmod +x "$1/claude"
}

# harness_copy DIR: a clone of the harness's launcher and tiers, as a git repository of its own.
harness_copy() {
  mkdir -p "$1"
  cp -R "$ROOT/bin" "$ROOT/tiers" "$1/"
  git init -q "$1"
  git -C "$1" config user.email test@example.invalid
  git -C "$1" config user.name test
  git -C "$1" config commit.gpgsign false
  git -C "$1" add -A
  git -C "$1" commit -q -m 写し
}

# The launcher starts only from committed settings, so it runs from a copy whose settings are committed,
# whatever the state of the working tree under test.
run_untrusted() {
  _c=$(scratch)/clone
  harness_copy "$_c"
  (PATH="$1:$PATH" GH_TOKEN=secret GITHUB_TOKEN=secret MY_SERVICE_KEY=secret SSH_AUTH_SOCK=/sock \
    sh "$_c/bin/uskn-harness" untrusted --model probe)
}

# arg_after DIR FLAG: the argument that follows FLAG.
arg_after() {
  awk -v f="$2" 'take { print; exit } $0 == f { take = 1 }' "$1/args"
}

untrusted_skips_user_layer() {
  d=$(scratch)
  fake_claude "$d"
  run_untrusted "$d"
  grep -qxF -- --setting-sources "$d/args"
  case ",$(arg_after "$d" --setting-sources)," in *,user,*) echo "user layer loaded"; return 1 ;; esac
  cmp "$(arg_after "$d" --settings)" "$UNTRUSTED"
  # Safe mode keeps the user layer's skills, plugins, hooks, and instructions out.
  grep -qxF -- --safe-mode "$d/args"
  # The person's own arguments pass through.
  grep -qxF -- probe "$d/args"
}

untrusted_refuses_edited_settings() {
  d=$(scratch)
  fake_claude "$d"
  c=$(scratch)/clone
  harness_copy "$c"
  (PATH="$d:$PATH" sh "$c/bin/uskn-harness" untrusted)
  test -f "$d/args"
  rm "$d/args"
  # An edit left in the working tree: here, the push rules are gone.
  grep -v 'git push' "$c/tiers/untrusted/settings.json" >"$c/new"
  cp "$c/new" "$c/tiers/untrusted/settings.json"
  fails sh -c 'PATH="$1:$PATH" sh "$2/bin/uskn-harness" untrusted 2>"$2.err"' x "$d" "$c"
  test ! -e "$d/args"
  grep -q 'tiers/untrusted/settings.json' "$c.err"
}

untrusted_no_push_allowlist() {
  s=$UNTRUSTED
  bash_denied "$s" "git push"
  bash_denied "$s" "git push origin feature"
  bash_denied "$s" "git -C repo push --force"
  bash_denied "$s" "gh pr create --fill"
  bash_denied "$s" "gh -R owner/repo pr create"
  bash_denied "$s" "gh api repos/o/r/pulls -f title=x"
  fails bash_denied "$s" "git pull"
  fails bash_denied "$s" "git clone https://github.com/o/r"
  json_has "$s" sandbox.network.strictAllowlist true
  json_has "$s" sandbox.allowUnsandboxedCommands false
  test -n "$(json_values "$s" sandbox.network.allowedDomains[])"
  fails json_has "$s" sandbox.network.allowedDomains[] '*'
  test -z "$(json_values "$s" permissions.allow[] | grep '^WebFetch')"
  json_has "$s" 'permissions.deny[]' WebFetch
}

# A deny rule matches the whole command line, so a push inside `sh -c` slips past a rule that starts with `git`.
untrusted_denies_wrapped_push() {
  s=$UNTRUSTED
  bash_denied "$s" "sh -c 'git push origin feature'"
  bash_denied "$s" 'bash -c "git push --dry-run origin HEAD"'
  bash_denied "$s" "cd repo && git push"
  bash_denied "$s" "/usr/bin/git push origin feature"
  bash_denied "$s" "sh -c 'git -C repo push'"
  bash_denied "$s" "sh -c 'gh pr create --fill'"
  bash_denied "$s" "bash -c 'gh -R owner/repo pr create'"
  bash_denied "$s" "sh -c 'gh api repos/o/r/pulls -f title=x'"
  fails bash_denied "$s" "sh -c 'git status'"
  fails bash_denied "$s" "sh -c 'git pull'"
}

untrusted_hides_credentials() {
  for p in '~/.ssh/**' '~/.aws/**' '~/.config/gh/**' '~/.config/gcloud/**' '~/.azure/**' '~/.gnupg/**' \
    '~/.kube/**' '~/.docker/config.json' '~/.git-credentials' '~/.netrc' '~/.npmrc' '~/.pypirc' \
    '~/.claude/.credentials.json' '~/.claude.json'; do
    json_has "$UNTRUSTED" 'permissions.deny[]' "Read($p)" || { echo "not denied: $p"; return 1; }
  done
  d=$(scratch)
  fake_claude "$d"
  run_untrusted "$d"
  fails grep -q '^GH_TOKEN=' "$d/env"
  fails grep -q '^GITHUB_TOKEN=' "$d/env"
  grep -qx 'CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1' "$d/env"
}

# The session keeps only the variables the launcher names, so a secret under any name stays behind.
untrusted_passes_named_env_only() {
  d=$(scratch)
  fake_claude "$d"
  run_untrusted "$d"
  fails grep -q '^MY_SERVICE_KEY=' "$d/env"
  fails grep -q '^SSH_AUTH_SOCK=' "$d/env"
  grep -q '^HOME=' "$d/env"
  grep -q '^PATH=' "$d/env"
}

# Reads outside the project: the file tools refuse them, and so does the sandbox for the commands it runs.
untrusted_blocks_outside_reads() {
  json_has "$UNTRUSTED" permissions.blockReadsOutsideWorkingDirectories true
  test -z "$(json_values "$UNTRUSTED" sandbox.filesystem.allowRead[])"
  fails json_has "$UNTRUSTED" sandbox.filesystem.disabled true
}

# guarded_repo DIR HOOK [CONF-LINES...]: a repository on `main` with a bare remote `origin` beside it, HOOK enabled
# as its pre-push hook, and a verify target that passes. Branch `feature` is checked out, one commit ahead.
guarded_repo() {
  _d=$1
  _hook=$2
  shift 2
  git init -q -b main "$_d"
  git -C "$_d" config user.email test@example.invalid
  git -C "$_d" config user.name test
  git -C "$_d" config commit.gpgsign false
  mkdir -p "$_d/.githooks"
  cp "$_hook" "$_d/.githooks/pre-push"
  chmod +x "$_d/.githooks/pre-push"
  printf 'verify:\n\t@true\n' >"$_d/Makefile"
  if [ $# -gt 0 ]; then printf '%s\n' "$@" >"$_d/harness.conf"; fi
  git -C "$_d" add -A
  git -C "$_d" commit -q -m 最初
  git init -q --bare "$_d.git"
  git -C "$_d" remote add origin "$_d.git"
  git -C "$_d" config core.hooksPath .githooks
  git -C "$_d" checkout -q -b feature
  echo more >"$_d/more.txt"
  git -C "$_d" add -A
  git -C "$_d" commit -q -m 足す
}

# cloud_push DIR COMMAND: run COMMAND, a shell command line, in DIR as a cloud session would.
cloud_push() {
  (cd "$1" && CLAUDE_CODE_REMOTE=true sh -c "$2") >/dev/null 2>"$1.err"
}

# The hook sees the refs git is about to update, so the guard does not depend on how the command is written.
unprotected_blocks_cloud_main_push() {
  r=$(scratch)/r
  guarded_repo "$r" "$UNPROTECTED_HOOK"
  git -C "$r" config alias.ship 'push origin HEAD:main'
  for c in "git push origin feature:main" "git push -u origin HEAD:main" "git push origin +feature:refs/heads/main" \
    "git push --all origin" 'git push origin "HEAD:$(echo main)"' 'b=main; git push origin "feature:$b"' \
    "git ship" "git -c push.default=upstream -c branch.feature.remote=origin -c branch.feature.merge=refs/heads/main push" \
    "sh -c 'git push origin feature:main'" "$(command -v git) push origin feature:main"; do
    if cloud_push "$r" "$c"; then echo "not blocked: $c"; return 1; fi
    grep -q '^pre-push: .*main' "$r.err" || { echo "no reason given: $c"; cat "$r.err"; return 1; }
    if git -C "$r.git" rev-parse --verify -q main >/dev/null; then echo "main reached the remote: $c"; return 1; fi
  done
  # Other branches go through.
  cloud_push "$r" "git push origin feature" || { echo "blocked: feature"; cat "$r.err"; return 1; }
  cloud_push "$r" "git push origin feature:claude/main-fix" || { echo "blocked: claude/main-fix"; return 1; }
  # Outside a cloud session, nothing is blocked.
  (cd "$r" && unset CLAUDE_CODE_REMOTE && git push -q origin feature:main) 2>/dev/null
  git -C "$r.git" rev-parse --verify -q main >/dev/null
  # Deleting the branch is a push to it.
  if cloud_push "$r" "git push origin :main"; then echo "not blocked: deletion"; return 1; fi
  # The integration branch is the one the settings file declares.
  t=$(scratch)/r
  guarded_repo "$t" "$UNPROTECTED_HOOK" "base_branch = trunk"
  if cloud_push "$t" "git push origin feature:trunk"; then echo "not blocked: trunk"; return 1; fi
  cloud_push "$t" "git push origin feature:main" || { echo "blocked: main, which is not the integration branch"; return 1; }
}

protected_has_no_main_guard() {
  fails grep -q 'CLAUDE_CODE_REMOTE' "$HOOK"
  r=$(scratch)/r
  guarded_repo "$r" "$HOOK"
  cloud_push "$r" "git push origin feature:main"
  git -C "$r.git" rev-parse --verify -q main >/dev/null
  # The guarded hook is the other one plus the guard: it holds every line of it, in order.
  grep -q 'CLAUDE_CODE_REMOTE' "$UNPROTECTED_HOOK"
  test -z "$(diff "$HOOK" "$UNPROTECTED_HOOK" | grep '^<')"
  # No settings the harness ships register a hook on the agent's commands for this.
  for s in $SHIPPED; do
    test -z "$(json_values "$s" 'hooks.PreToolUse[].hooks[].command')"
  done
}

# credential_modes SETTINGS: one line `PATH MODE` for each entry of sandbox.credentials.files.
credential_modes() {
  json_paths "$1" | awk '
    index($0, "sandbox.credentials.files[].path=") == 1 { p = substr($0, 34) }
    index($0, "sandbox.credentials.files[].mode=") == 1 { m = substr($0, 34) }
    p != "" && m != "" { print p " " m; p = ""; m = "" }
  '
}

# The sandbox hides SSH and cloud credentials by itself since 2.1.341, but not npm's or Docker's. The gh hosts file
# stays readable: a sandboxed `git push` authenticates with its token (docs/assumptions.md).
dev_hides_package_credentials() {
  for p in '~/.npmrc' '~/.docker/config.json'; do
    credential_modes "$DEV" | grep -qxF "$p deny" || { echo "not hidden: $p"; return 1; }
  done
  if credential_modes "$DEV" | grep -q '^~/.config/gh'; then echo "gh hidden in the common settings"; return 1; fi
}

# The sign-in file Claude Code keeps where it cannot use a keychain. The sandbox hides it by default, but not from the
# file tools, and not in some sessions of the desktop app.
dev_hides_claude_sign_in() {
  json_has "$DEV" 'permissions.deny[]' 'Read(~/.claude/.credentials.json)'
  credential_modes "$DEV" | grep -qxF '~/.claude/.credentials.json deny'
}

# An agent installing a skill from the public skills.sh listing: in December 2026 most of it was fake.
skills_add_denied() {
  for s in $SHIPPED; do
    for c in "npx skills add owner/repo" "npx -y skills add owner/repo" "npx --yes skills@latest add owner/repo" \
      "npx skills@1.2.3 add owner/repo --skill x" "bunx skills add owner/repo" "pnpm dlx skills add owner/repo" \
      "yarn dlx skills add owner/repo" "pnpx skills add owner/repo" "npm exec skills add owner/repo" \
      "sh -c 'npx skills add owner/repo'" "cd repo && npx skills add owner/repo"; do
      bash_denied "$s" "$c" || { echo "$s does not deny: $c"; return 1; }
    done
    for c in "cd skills && git add ." "git add skills/ui" "ls ~/.claude/skills" "npx prettier --write skills/ui"; do
      if bash_denied "$s" "$c"; then echo "$s denies: $c"; return 1; fi
    done
  done
}

# In a host's settings, a command that runs outside the sandbox does not also skip the prompt: git, for one, can
# start any program (`git -c alias.x='!sh' x`).
host_excluded_commands_not_allowed() {
  for s in "$ROOT"/hosts/*/settings.json; do
    json_values "$s" 'sandbox.excludedCommands[]' | while IFS= read -r e; do
      if json_has "$s" 'permissions.allow[]' "Bash($e)"; then echo "$s allows excluded: $e"; exit 1; fi
    done || return 1
  done
}

# Claude Code keeps a call that starts with sudo, eval, or xargs in the sandbox, whatever the list says
# (docs/assumptions.md), so such an entry only looks as if it worked.
host_exclusions_take_effect() {
  for s in "$ROOT"/hosts/*/settings.json; do
    if json_values "$s" 'sandbox.excludedCommands[]' | grep -E '^(sudo|eval|xargs|unshare|cd)( |$)'; then
      echo "no effect: $s"
      return 1
    fi
  done
}

# A launcher that starts any program given to it takes every program out of the sandbox.
host_exclusions_name_tools() {
  for s in "$ROOT"/hosts/*/settings.json; do
    if json_values "$s" 'sandbox.excludedCommands[]' |
      grep -xE '(\*|sh|bash|zsh|env|nohup|time|timeout|node|npx|pnpm|npm|bun|bunx|python|python3|make|mise|mise (x|exec|run|r)|go|go run|script|osascript|open) ?\*?'; then
      echo "takes any program out: $s"
      return 1
    fi
  done
}

# A host that allows root wrappers with `sudo -n` runs `uskn-harness sudo` outside the sandbox, but never without the
# permission mode's review: uskn-harness is a script of the user's own, so an agent that changed it would otherwise
# run anything outside the sandbox unseen.
host_root_wrappers_reviewed() {
  for s in "$ROOT"/hosts/*/settings.json; do
    if json_values "$s" 'permissions.allow[]' | grep -E '^Bash\((sh )?[^ ]*uskn-harness( sudo.*| ?\*)?\)$'; then
      echo "$s: runs without review"
      return 1
    fi
    json_values "$s" 'permissions.allow[]' | grep -q '^Bash(sudo -n /usr/local/libexec/claude-sudo/' || continue
    json_has "$s" 'sandbox.excludedCommands[]' 'uskn-harness *' || { echo "$s: uskn-harness stays inside"; return 1; }
  done
}

# root_wrappers DIR: a `sudo` in DIR/bin that writes its arguments, one per line, to DIR/args, and wrappers in DIR/w.
root_wrappers() {
  mkdir -p "$1/bin" "$1/w"
  printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$@" >"$(dirname "$0")/../args"' 'exit 7' >"$1/bin/sudo"
  for w in ms-read ms-approve; do printf '#!/bin/sh\n' >"$1/w/$w"; done
  chmod +x "$1/bin/sudo" "$1/w/ms-read" "$1/w/ms-approve"
}

run_sudo() {
  _d=$1
  shift
  PATH="$_d/bin:$PATH" USKN_HARNESS_SUDO_DIR="$_d/w" sh "$ROOT/bin/uskn-harness" sudo "$@"
}

sudo_runs_wrapper() {
  d=$(scratch)
  root_wrappers "$d"
  code=0
  run_sudo "$d" ms-read 'a b' --flag || code=$?
  test "$code" = 7
  printf '%s\n' -n "$d/w/ms-read" 'a b' --flag | cmp - "$d/args"
}

sudo_refuses_others() {
  d=$(scratch)
  root_wrappers "$d"
  for n in ms-approve ms-none /bin/sh ../bin/sudo . .. -u ''; do
    if run_sudo "$d" "$n" 2>"$d/err"; then echo "ran: $n"; return 1; fi
    test ! -e "$d/args" || { echo "reached sudo: $n"; return 1; }
    test -s "$d/err"
  done
  fails run_sudo "$d" 2>/dev/null
  test ! -e "$d/args"
}

# Every Unix socket includes Docker's, which controls the host.
no_all_unix_sockets() {
  for s in $SHIPPED $USER_LAYER; do
    if json_has "$s" sandbox.network.allowAllUnixSockets true; then echo "all sockets in $s"; return 1; fi
  done
}

# In the user layer, Claude Code ignores a top-level effortLevel for Opus 5.5, Sonnet 5.5, Haiku 5.5, Fable 5.2, and
# newer models; a level goes per model under modelSettings.
user_layer_effort_per_model() {
  for s in $USER_LAYER; do
    if json_paths "$s" | grep -q '^effortLevel='; then echo "top-level effortLevel in $s"; return 1; fi
  done
}

# A host that picks a model also picks its effort, per model: the owner chose medium for aimini (2026-12-24).
host_model_has_effort() {
  for s in "$ROOT"/hosts/*/settings.json; do
    [ -n "$(json_values "$s" model)" ] || continue
    json_paths "$s" | grep -q '^modelSettings\.[^.]*\.effortLevel=' || { echo "no per-model effort: $s"; return 1; }
  done
}

# The monthly survey reads the transcripts of the whole month before, so a host that sets how long they stay keeps
# them for 60 days or more.
hosts_keep_transcripts() {
  for s in "$ROOT"/hosts/*/settings.json; do
    days=$(json_values "$s" cleanupPeriodDays)
    [ -z "$days" ] || [ "$days" -ge 60 ] || { echo "$s keeps transcripts for $days days"; return 1; }
  done
}

# Hosts follow `main`, as README says.
hosts_follow_main() {
  for s in "$ROOT"/hosts/*/settings.json; do
    r=$(json_values "$s" 'extraKnownMarketplaces.uskn-harness.source.ref')
    if [ -n "$r" ] && [ "$r" != main ]; then echo "$s follows $r"; return 1; fi
  done
}

# The harness's marketplace updates by itself: what it holds from outside is pinned, and a pin waits before it moves
# (README「固定の更新」). No other one may, since its plugins follow somebody else's branch with nothing to wait for.
hosts_update_harness_alone() {
  for s in "$ROOT"/hosts/*/settings.json; do
    names=$(json_paths "$s" | sed -n 's/^extraKnownMarketplaces\.\(.*\)\.source\.source=.*/\1/p')
    for name in $names; do
      if [ "$name" = uskn-harness ]; then want=true; else want=; fi
      have=$(json_values "$s" "extraKnownMarketplaces.$name.autoUpdate")
      [ "$have" != false ] || have=
      [ "$have" = "$want" ] || { echo "$s: autoUpdate of $name is '$have'"; return 1; }
    done
  done
}

# The gh hosts file is hidden on a host whose git and gh run outside the sandbox.
host_hides_gh_when_git_excluded() {
  for s in "$ROOT"/hosts/*/settings.json; do
    json_has "$s" 'sandbox.excludedCommands[]' 'git *' || continue
    json_has "$s" 'sandbox.excludedCommands[]' 'gh *' || continue
    credential_modes "$s" | grep -qxF '~/.config/gh/hosts.yml deny' || { echo "gh token readable: $s"; return 1; }
  done
}

# Inside the macOS sandbox, /usr/bin/diff reads neither a pipe nor /dev/null, so `make verify` and `install --dry-run`
# would fail there.
diff_reads_files() {
  if grep -nE '(^|[^a-z_-])diff( +-[A-Za-z]+| +-L +[^ ]+)*( +[^ |]+)? +(-|/dev/null)( |$)' "$ROOT"/scripts/*.sh "$ROOT"/tests/*.sh "$ROOT/bin/uskn-harness" |
    grep -v '^[^:]*:[0-9]*:[[:space:]]*#'; then
    echo "diff reads a pipe or /dev/null"
    return 1
  fi
}

tests_stay_in_tmpdir() {
  tmp="/$(printf 't''mp')"
  for f in "$ROOT"/tests/*.sh; do
    # Every call of mktemp names a template under $TMPDIR.
    if grep -n 'mktemp[ ]' "$f" | grep -v '^[0-9]*:[[:space:]]*#' | grep -v 'mktemp\( -d\)\{0,1\} "\${TMPDIR:-'; then
      echo "a temporary file outside \$TMPDIR in $f"
      return 1
    fi
    # No other literal temp directory.
    if sed "s|\${TMPDIR:-$tmp}||g" "$f" | grep -n -e "$tmp/" -e "$tmp\"" -e "/var$tmp" -e 'TMPDIR''=' >/dev/null; then
      echo "a temp path outside \$TMPDIR in $f"
      return 1
    fi
  done
}

it "INV-08：dev と untrusted の設定は、プロジェクトと一時フォルダーの外に、書き込みの許可を持たない" no_write_grants
it "INV-08：dev と untrusted の設定は、作業フォルダーの外のファイルを編集する道具の呼び出しを拒否する" edit_tools_stay_inside
it "INV-08：配る設定のどれも、次のセッションに残る追加の作業フォルダーを持たない" no_lasting_directories
it "INV-09：配る設定のどれも、設定ファイルへのエージェントの書き込みを拒否する" settings_edits_denied
it "INV-09：配る設定のどれも、エージェントによる uskn-harness install と uskn-harness init の実行を拒否する" install_init_denied
it "dev の設定は、sandboxを外す再実行を、毎回の確認に回す規則を持たない" dev_unsandboxed_retry_follows_mode
it "配る設定のどれも、エージェントによる uskn-harness trust の実行を拒否し、doctor --counts は拒否しない" trust_denied
it "INV-09：配る設定のどれも、install を含む uskn-harness update のエージェントによる実行を拒否する" update_denied
it "配る設定のどれも、エージェントによる信頼の記録とinstallの記録の書き換えを拒否する" trust_record_edits_denied
it "dev の設定は、接続先を制限しない" dev_network_open
it "macOSの dev の設定は、手元のポートを開くことを許す" dev_local_binding
it "uskn-harness untrusted の起動は、ユーザー層の設定を読み込まない" untrusted_skips_user_layer
it "untrusted の設定は、pushとPRの作成を拒否し、接続先を許可の一覧に限る" untrusted_no_push_allowlist
it "untrusted の設定は、sh -c などで包んだpushとPRの作成も拒否する" untrusted_denies_wrapped_push
it "untrusted の設定は、認証情報の置き場の読み取りを拒否する" untrusted_hides_credentials
it "uskn-harness untrusted の起動は、名前を挙げた環境変数だけを渡す" untrusted_passes_named_env_only
it "uskn-harness untrusted の起動は、cloneの設定にコミットしていない書き換えがあるとき、起動しない" untrusted_refuses_edited_settings
it "untrusted の設定は、作業フォルダーの外の読み取りを拒否する" untrusted_blocks_outside_reads
it "ブランチ保護が無いと答えたリポジトリに置くpre-pushのhookは、クラウドのセッションからの統合先のブランチへのpushを、コマンドの書き方によらず止める" unprotected_blocks_cloud_main_push
it "ブランチ保護があると答えたリポジトリに置くpre-pushのhookと設定は、mainへのpushを止める仕組みを含まない" protected_has_no_main_guard
it "dev の設定は、sandboxの中から npm と Docker の資格情報を読ませず、gh のトークンは読ませる" dev_hides_package_credentials
it "dev の設定は、Claude Codeのサインインのファイルを、Readの道具にも、sandboxの中のコマンドにも読ませない" dev_hides_claude_sign_in
it "配る設定のどれも、エージェントが skills.sh の一覧からスキルを入れるコマンドを拒否し、似た形の無害なコマンドは拒否しない" skills_add_denied
it "端末の設定は、sandboxの外で動かすコマンドを、確認なしの許可の一覧に入れない" host_excluded_commands_not_allowed
it "端末の設定は、sandboxの外で動かす一覧に、sudo のように書いても効かないコマンドを入れない" host_exclusions_take_effect
it "端末の設定は、sandboxの外で動かす一覧に、渡されたプログラムを何でも起動するコマンドを入れない" host_exclusions_name_tools
it "端末の設定は、uskn-harness sudo をsandboxの外で動かし、確認なしの許可の一覧には入れない" host_root_wrappers_reviewed
it "uskn-harness sudo は、所有者が置いたラッパーを、引数を変えずに sudo -n で起動し、終了コードを返す" sudo_runs_wrapper
it "uskn-harness sudo は、置いていない名前、パス、承認のラッパーを起動しない" sudo_refuses_others
it "配る設定と端末の設定のどれも、sandboxの中からすべてのUnixソケットへの接続を許さない" no_all_unix_sockets
it "ユーザー層に置く設定は、新しいモデルで無視される最上位の effortLevel を持たない" user_layer_effort_per_model
it "モデルを選ぶ端末の設定は、そのモデルの effort を modelSettings で指定する" host_model_has_effort
it "会話の記録の保存日数を決める端末の設定は、60日以上残す" hosts_keep_transcripts
it "端末の設定は、ハーネスのプラグインを main の参照で追う" hosts_follow_main
it "端末の設定は、固定したハーネスのmarketplaceだけを自動で更新し、ほかのmarketplaceを自動で更新しない" hosts_update_harness_alone
it "git と gh をsandboxの外で動かす端末の設定は、sandboxの中から gh のトークンを読ませない" host_hides_gh_when_git_excluded
it "スクリプトとテストが、macOSのsandboxの中で落ちる、パイプか /dev/null を diff に読ませる書き方をしていない" diff_reads_files
it "テストが、\$TMPDIR の外に一時ファイルを作る書き方をしていない" tests_stay_in_tmpdir
finish
