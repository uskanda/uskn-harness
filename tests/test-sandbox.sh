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
UNPROTECTED="$ROOT/templates/product-unprotected/.claude/settings.json"
TIERS="$DEV $UNTRUSTED"
SHIPPED="$DEV $UNTRUSTED $PROTECTED $UNPROTECTED $ROOT/.claude/settings.json"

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

dev_asks_before_unsandboxed_retry() {
  json_has "$DEV" 'permissions.ask[]' 'Bash(dangerouslyDisableSandbox:true)'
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

run_untrusted() {
  (PATH="$1:$PATH" GH_TOKEN=secret GITHUB_TOKEN=secret sh "$ROOT/bin/uskn-harness" untrusted --model probe)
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
  # The person's own arguments pass through.
  grep -qxF -- probe "$d/args"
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

# The PreToolUse command of a settings file, for the Bash tool.
pre_tool_command() {
  json_values "$1" 'hooks.PreToolUse[].hooks[].command' | head -n 1
}

# push_hook REPO REMOTE COMMAND: run the template's PreToolUse hook on a Bash call of COMMAND, in a session whose
# CLAUDE_CODE_REMOTE is REMOTE ("" for unset). Prints the exit status.
push_hook() {
  _cmd=$(pre_tool_command "$UNPROTECTED")
  _json=$(printf '%s' "$3" | sed 's/\\/\\\\/g; s/"/\\"/g')
  printf '{"tool_name":"Bash","tool_input":{"command":"%s","description":"x"}}' "$_json" >"$1.in"
  _st=0
  if [ -n "$2" ]; then
    (cd "$1" && CLAUDE_PROJECT_DIR=$1 CLAUDE_CODE_REMOTE=$2 sh -c "$_cmd" <"$1.in" >/dev/null 2>&1) || _st=$?
  else
    (cd "$1" && unset CLAUDE_CODE_REMOTE && CLAUDE_PROJECT_DIR=$1 sh -c "$_cmd" <"$1.in" >/dev/null 2>&1) || _st=$?
  fi
  echo "$_st"
}

product_repo() {
  git init -q "$1"
  git -C "$1" checkout -q -b "$2"
  mkdir -p "$1/.claude"
  cp -R "$ROOT/templates/product-unprotected/.claude/." "$1/.claude/"
}

unprotected_blocks_cloud_main_push() {
  test -n "$(pre_tool_command "$UNPROTECTED")"
  # The unprotected template holds the whole protected one.
  json_paths "$PROTECTED" | while IFS= read -r line; do
    json_paths "$UNPROTECTED" | grep -qxF -- "$line" || { echo "missing: $line"; exit 1; }
  done
  r=$(scratch)/r
  product_repo "$r" feature
  for c in "git push origin main" "git push -u origin HEAD:main" "git push origin +feature:refs/heads/main" \
    "git push origin :main" "git push --all origin" "cd x && git -C . push origin main" "git push 'origin' \"main\""; do
    test "$(push_hook "$r" true "$c")" = 2 || { echo "not blocked: $c"; return 1; }
  done
  for c in "git push origin feature" "git push -u origin claude/main-fix" "git push" "git status" "echo main"; do
    test "$(push_hook "$r" true "$c")" = 0 || { echo "blocked: $c"; return 1; }
  done
  # Outside a cloud session, nothing is blocked.
  test "$(push_hook "$r" "" "git push origin main")" = 0
  # On main, a push that names no branch pushes main.
  m=$(scratch)/m
  product_repo "$m" main
  test "$(push_hook "$m" true "git push")" = 2
  test "$(push_hook "$m" true "git push origin HEAD")" = 2
  test "$(push_hook "$m" "" "git push")" = 0
}

protected_has_no_main_guard() {
  test -z "$(pre_tool_command "$PROTECTED")"
  test ! -e "$ROOT/templates/product/.claude/hooks"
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
it "dev の設定は、sandboxを外す再実行に人の確認を求める" dev_asks_before_unsandboxed_retry
it "dev の設定は、接続先を制限しない" dev_network_open
it "macOSの dev の設定は、手元のポートを開くことを許す" dev_local_binding
it "uskn-harness untrusted の起動は、ユーザー層の設定を読み込まない" untrusted_skips_user_layer
it "untrusted の設定は、pushとPRの作成を拒否し、接続先を許可の一覧に限る" untrusted_no_push_allowlist
it "untrusted の設定は、認証情報の置き場の読み取りを拒否する" untrusted_hides_credentials
it "ブランチ保護が無いと答えたリポジトリに置く設定は、クラウドのセッションからのmainへのpushを止める" unprotected_blocks_cloud_main_push
it "ブランチ保護があると答えたリポジトリに置く設定は、mainへのpushを止める仕組みを含まない" protected_has_no_main_guard
it "テストが、\$TMPDIR の外に一時ファイルを作る書き方をしていない" tests_stay_in_tmpdir
finish
