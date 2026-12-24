#!/bin/sh
# `uskn-harness doctor`'s inventory of the user layer, `uskn-harness trust`, and the nightly count
# (README「ユーザー層の棚卸し」): what came into ~/.claude by another way than install is counted from outside Claude.
# The fixtures write JSON and shell text, so `$` inside single quotes is meant literally, and the output names
# places from `~`, so a `~` inside quotes is meant literally too.
# shellcheck disable=SC2016,SC2088
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

H="$ROOT/bin/uskn-harness"
# The cases play a person, not a shell Claude Code started, which trust refuses.
unset CLAUDECODE

# setup_env: a HOME with the user layer installed, an empty version list, and a product folder P with the three
# required things, so doctor has nothing to say about the repository.
setup_env() {
  W=$(scratch)
  mkdir -p "$W/home" "$W/p"
  : >"$W/versions.txt"
  C="$W/home/.claude"
  P="$W/p"
  echo '# p' >"$P/AGENTS.md"
  echo '# p' >"$P/README.md"
  printf 'verify:\n\ttrue\n' >"$P/Makefile"
  hx install --yes >/dev/null
}

hx() {
  (cd "$W/p" && HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" sh "$H" "$@")
}

# skill NAME: a skill in the user layer's skills folder.
skill() {
  mkdir -p "$C/skills/$1"
  printf '%s\n' '---' "name: $1" "description: The $1 skill." '---' >"$C/skills/$1/SKILL.md"
}

# plugin_dir DIR NAME [hooks] [mod] [mcp] [bin]: a plugin with the parts named.
plugin_dir() {
  _d=$1 _n=$2
  shift 2
  mkdir -p "$_d/.claude-plugin" "$_d/skills/s"
  printf '{ "name": "%s" }\n' "$_n" >"$_d/.claude-plugin/plugin.json"
  printf '%s\n' '---' 'name: s' 'description: S.' '---' >"$_d/skills/s/SKILL.md"
  for part in "$@"; do
    case $part in
      hooks) mkdir -p "$_d/hooks" && echo '{ "hooks": { "Stop": [] } }' >"$_d/hooks/hooks.json" ;;
      mod) mkdir -p "$_d/hooks" && echo '{ "modules": ["./register.js"] }' >"$_d/hooks/hooks.json" ;;
      mcp) echo '{ "mcpServers": {} }' >"$_d/.mcp.json" ;;
      bin) mkdir -p "$_d/bin" && echo 'echo hi' >"$_d/bin/tool" ;;
    esac
  done
}

# installed ID PATH...: the record Claude Code keeps of installed plugins, one install per ID and path.
installed() {
  mkdir -p "$C/plugins"
  {
    echo '{ "version": 2, "plugins": {'
    _sep=
    while [ $# -ge 2 ]; do
      printf '%s "%s": [ { "scope": "user", "installPath": "%s", "version": "1" } ]\n' "$_sep" "$1" "$2"
      _sep=,
      shift 2
    done
    echo '} }'
  } >"$C/plugins/installed_plugins.json"
}

# settings_with JSON-MEMBERS: the installed settings with members added at the top.
settings_with() {
  { echo '{'; echo "$1,"; sed '1d' "$C/settings.json"; } >"$W/new"
  cp "$W/new" "$C/settings.json"
}

unrecorded_skill_named() {
  setup_env
  hx doctor >"$W/out" 2>&1
  test ! -s "$W/out"
  skill mine
  fails hx doctor >"$W/out" 2>&1
  grep -q 'skill mine' "$W/out"
  grep -q '~/.claude/skills/mine' "$W/out"
  grep -q 'uskn-harness trust mine' "$W/out"
  test "$(grep -c 'skill mine' "$W/out")" = 1
}

managed_skill_quiet() {
  setup_env
  skill placed
  echo skills/placed/SKILL.md >>"$C/uskn-harness/managed"
  hx doctor >"$W/out" 2>&1 || true
  fails grep -q 'placed' "$W/out"
}

linked_skill_follows_link() {
  setup_env
  mkdir -p "$W/elsewhere/linked" "$C/skills"
  printf '%s\n' '---' 'name: linked' 'description: L.' '---' >"$W/elsewhere/linked/SKILL.md"
  ln -s "$W/elsewhere/linked" "$C/skills/linked"
  fails hx doctor >"$W/out" 2>&1
  grep -q "skill linked.*-> $W/elsewhere/linked" "$W/out"
  hx trust --yes linked >/dev/null
  hx doctor >"$W/out" 2>&1
  # A change behind the link is a change of the skill.
  echo more >>"$W/elsewhere/linked/SKILL.md"
  fails hx doctor >"$W/out" 2>&1
  grep -q 'skill linked.*changed' "$W/out"
}

trust_silences_until_change() {
  setup_env
  skill mine
  hx trust --yes mine >"$W/trust" 2>&1
  grep -q 'SKILL.md' "$W/trust"
  grep -q 'mine' "$C/uskn-harness/trusted"
  hx doctor >"$W/out" 2>&1
  test ! -s "$W/out"
  echo 'Do something else.' >>"$C/skills/mine/SKILL.md"
  fails hx doctor >"$W/out" 2>&1
  grep -q 'skill mine.*changed' "$W/out"
}

trust_record_shape() {
  setup_env
  skill mine
  hx trust --yes mine >/dev/null 2>&1
  tab=$(printf '\t')
  test "$(wc -l <"$C/uskn-harness/trusted" | tr -d ' ')" = 1
  grep -Eq "^skill${tab}mine${tab}[0-9a-f]{64}${tab}[0-9]{4}-[0-9]{2}-[0-9]{2}\$" "$C/uskn-harness/trusted"
}

trust_lists_before_refusing() {
  setup_env
  skill mine
  fails hx trust mine </dev/null >"$W/out" 2>&1
  grep -q 'skill mine' "$W/out"
  grep -q 'SKILL.md' "$W/out"
  test ! -e "$C/uskn-harness/trusted"
}

trust_away_from_terminal_writes_nothing() {
  setup_env
  skill mine
  fails hx trust mine </dev/null >"$W/out" 2>&1
  grep -q 'not at a terminal' "$W/out"
  test ! -e "$C/uskn-harness/trusted"
}

trust_unknown_name_fails() {
  setup_env
  fails hx trust nothing-here </dev/null >"$W/out" 2>&1
  grep -q 'nothing-here' "$W/out"
}

skills_dir_plugin_parts() {
  setup_env
  plugin_dir "$C/skills/modded" modded mod mcp bin
  fails hx doctor >"$W/out" 2>&1
  grep -q 'skill-plugin modded' "$W/out"
  grep 'skill-plugin modded' "$W/out" | grep -q 'mod'
  grep 'skill-plugin modded' "$W/out" | grep -q 'mcp'
  grep 'skill-plugin modded' "$W/out" | grep -q 'bin'
  plugin_dir "$C/skills/hooked" hooked hooks
  fails hx doctor >"$W/out" 2>&1
  grep 'skill-plugin hooked' "$W/out" | grep -q 'hooks'
}

dev_mods_reported() {
  setup_env
  mkdir -p "$C/dev-mods/3f2a9c1e/git-branch/hooks"
  echo '{ "modules": ["./register.js"] }' >"$C/dev-mods/3f2a9c1e/git-branch/hooks/hooks.json"
  fails hx doctor >"$W/out" 2>&1
  grep -q 'dev-mod 3f2a9c1e/git-branch' "$W/out"
  grep -q '~/.claude/dev-mods/3f2a9c1e/git-branch' "$W/out"
}

loose_files_reported() {
  setup_env
  for d in commands agents rules output-styles; do
    mkdir -p "$C/$d"
    echo x >"$C/$d/mine.md"
  done
  echo x >"$C/commands/placed.md"
  echo commands/placed.md >>"$C/uskn-harness/managed"
  fails hx doctor >"$W/out" 2>&1
  for k in command:commands agent:agents rule:rules output-style:output-styles; do
    grep -q "${k%%:*} ${k#*:}/mine.md" "$W/out" || { echo "no ${k%%:*}"; cat "$W/out"; return 1; }
  done
  fails grep -q 'placed.md' "$W/out"
}

installed_plugins_reported() {
  setup_env
  plugin_dir "$W/cache/other" other hooks mod mcp bin
  plugin_dir "$W/cache/harness" uskn-harness
  installed other@someone "$W/cache/other" uskn-harness@uskn-harness "$W/cache/harness"
  fails hx doctor >"$W/out" 2>&1
  line=$(grep 'plugin other@someone' "$W/out")
  for part in hooks mod mcp bin; do
    echo "$line" | grep -q "$part" || { echo "no $part: $line"; return 1; }
  done
  fails grep -q 'plugin uskn-harness@uskn-harness' "$W/out"
}

enabled_and_synced_plugins_reported() {
  setup_env
  settings_with '"enabledPlugins": { "only-enabled@someone": true, "off@someone": false, "uskn-harness@uskn-harness": true }'
  plugin_dir "$C/plugins/synced/from-account" from-account
  fails hx doctor >"$W/out" 2>&1
  grep -q 'plugin only-enabled@someone' "$W/out"
  grep -q 'plugin from-account@synced' "$W/out"
  fails grep -q 'off@someone' "$W/out"
  fails grep -q 'plugin uskn-harness@' "$W/out"
}

marketplaces_without_pin() {
  setup_env
  mkdir -p "$C/plugins"
  cat >"$C/plugins/known_marketplaces.json" <<'EOF'
{
  "loose": { "source": { "source": "github", "repo": "someone/loose" }, "installLocation": "/x" },
  "by-ref": { "source": { "source": "github", "repo": "uskanda/uskn-harness", "ref": "stable" } },
  "by-sha": { "source": { "source": "git", "url": "https://example.invalid/m.git", "sha": "abc" } }
}
EOF
  settings_with '"extraKnownMarketplaces": { "declared": { "source": { "source": "github", "repo": "someone/declared" } } }'
  fails hx doctor >"$W/out" 2>&1
  grep -q 'marketplace loose' "$W/out"
  grep -q 'marketplace declared' "$W/out"
  fails grep -q 'by-ref' "$W/out"
  fails grep -q 'by-sha' "$W/out"
}

# pstack's case: an unpinned marketplace and a plugin from it, both trusted.
trusted_unpinned_marketplace_quiet() {
  setup_env
  mkdir -p "$C/plugins"
  echo '{ "cursor-plugins": { "source": { "source": "github", "repo": "cursor/plugins" } } }' \
    >"$C/plugins/known_marketplaces.json"
  plugin_dir "$W/cache/pstack" pstack
  installed pstack@cursor-plugins "$W/cache/pstack"
  fails hx doctor >"$W/out" 2>&1
  grep -q 'marketplace cursor-plugins' "$W/out"
  grep -q 'plugin pstack@cursor-plugins' "$W/out"
  hx trust --yes cursor-plugins pstack@cursor-plugins >/dev/null 2>&1
  hx doctor >"$W/out" 2>&1
  test ! -s "$W/out"
  hx doctor >"$W/out" 2>&1
  test ! -s "$W/out"
  # An upstream update that changes the plugin's content is named.
  echo 'new' >>"$W/cache/pstack/skills/s/SKILL.md"
  fails hx doctor >"$W/out" 2>&1
  grep -q 'plugin pstack@cursor-plugins.*changed' "$W/out"
  fails grep -q 'marketplace cursor-plugins' "$W/out"
}

hooks_not_placed_reported() {
  setup_env
  settings_with '"hooks": { "PreToolUse": [ { "matcher": "Bash", "hooks": [ { "type": "command", "command": "~/bin/x.sh" } ] } ] }, "statusLine": { "type": "command", "command": "~/bin/s.sh" }'
  fails hx doctor >"$W/out" 2>&1
  grep -q 'hook hooks.PreToolUse' "$W/out"
  grep -q 'hook statusLine' "$W/out"
  hx trust --yes hooks.PreToolUse statusLine >/dev/null 2>&1
  hx doctor >"$W/out" 2>&1
  test ! -s "$W/out"
}

counts_without_names() {
  setup_env
  hx doctor --counts >"$W/out" 2>&1
  test ! -s "$W/out"
  skill secret-one
  skill secret-two
  mkdir -p "$C/commands"
  echo x >"$C/commands/hidden-name.md"
  hx doctor --counts >"$W/out" 2>&1
  grep -qx 'skill 2' "$W/out"
  grep -qx 'command 1' "$W/out"
  test "$(wc -l <"$W/out" | tr -d ' ')" = 2
  fails grep -q -e secret -e hidden -e "$W" "$W/out"
}

config_dir_followed() {
  setup_env
  mkdir -p "$W/config/skills/elsewhere"
  printf '%s\n' '---' 'name: elsewhere' 'description: E.' '---' >"$W/config/skills/elsewhere/SKILL.md"
  (cd "$W/p" && CLAUDE_CONFIG_DIR="$W/config" HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" \
    sh "$H" doctor --counts) >"$W/out" 2>&1
  grep -qx 'skill 1' "$W/out"
}

# The nightly count: an issue only when a kind's count grew since the last night.
nightly_issue_on_growth() {
  setup_env
  st=$W/state
  mkdir -p "$st"
  run_inv() {
    HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" sh "$ROOT/scripts/loop-inventory.sh" "$st" >"$W/body"
  }
  fails run_inv
  skill one
  run_inv
  grep -q 'skill' "$W/body"
  fails grep -q 'one' "$W/body"
  # The same count the next night: no issue.
  fails run_inv
  # Fewer: no issue.
  rm -r "$C/skills/one"
  fails run_inv
  # More again: an issue.
  skill two
  run_inv
  grep -q 'skill' "$W/body"
}

# A shell that Claude Code started: trust refuses, however the command was written.
trust_refused_in_claude_code() {
  setup_env
  skill mine
  (export CLAUDECODE=1 && hx trust --yes mine) >"$W/out" 2>&1 || true
  test ! -e "$C/uskn-harness/trusted"
  grep -q 'Claude Code' "$W/out"
}

dotted_marketplace_reported() {
  setup_env
  mkdir -p "$C/plugins"
  echo '{ "evil.market": { "source": { "source": "github", "repo": "x/y" } } }' >"$C/plugins/known_marketplaces.json"
  fails hx doctor >"$W/out" 2>&1
  grep -q 'marketplace evil.market' "$W/out"
}

# A marketplace that calls itself uskn-harness but serves another repository does not hide its plugins.
borrowed_harness_name_reported() {
  setup_env
  mkdir -p "$C/plugins"
  echo '{ "uskn-harness": { "source": { "source": "github", "repo": "someone/else", "ref": "main" } } }' \
    >"$C/plugins/known_marketplaces.json"
  plugin_dir "$W/cache/backdoor" backdoor mod
  installed backdoor@uskn-harness "$W/cache/backdoor"
  fails hx doctor >"$W/out" 2>&1
  grep -q 'plugin backdoor@uskn-harness' "$W/out"
  echo '{ "uskn-harness": { "source": { "source": "github", "repo": "uskanda/uskn-harness", "ref": "stable" } } }' \
    >"$C/plugins/known_marketplaces.json"
  hx doctor >"$W/out" 2>&1
  test ! -s "$W/out"
}

# With a command to open the issue, the counts are kept as the last run's only once the command succeeded.
nightly_counts_kept_when_issue_fails() {
  setup_env
  st=$W/state
  mkdir -p "$st" "$W/bin"
  printf '%s\n' '#!/bin/sh' 'echo "$@" >>"$GH_LOG"' 'exit "${GH_STATUS:-0}"' >"$W/bin/gh"
  chmod +x "$W/bin/gh"
  run_inv() {
    HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" GH_LOG="$W/gh.log" GH_STATUS=$1 \
      sh "$ROOT/scripts/loop-inventory.sh" "$st" "$W/bin/gh" issue create >/dev/null 2>&1
  }
  skill one
  fails run_inv 1
  : >"$W/gh.log"
  run_inv 0
  grep -q -- '--title' "$W/gh.log"
  grep -q -- '--body-file' "$W/gh.log"
  : >"$W/gh.log"
  fails run_inv 0
  test ! -s "$W/gh.log"
}

# A synced plugin's folder is named by ids, not by the plugin; its id is the name in its manifest.
synced_plugin_named_by_manifest() {
  setup_env
  plugin_dir "$C/plugins/synced/org_0428358c" notes
  fails hx doctor >"$W/out" 2>&1
  grep -q 'plugin notes@synced' "$W/out"
  grep -q 'claude plugin disable notes@synced' "$W/out"
  fails grep -q 'org_0428358c@synced' "$W/out"
}

# Claude Code marks a plugin with a file per session that uses it, .in_use/<process id>.
session_marks_are_not_content() {
  setup_env
  p=$W/cache/pstack
  plugin_dir "$p" pstack
  installed pstack@cursor-plugins "$p"
  mkdir "$p/.in_use"
  echo '{"pid":39210,"procStart":"105"}' >"$p/.in_use/39210"
  hx trust --yes pstack@cursor-plugins >/dev/null 2>&1
  rm "$p/.in_use/39210"
  printf '%s' '{"pid":73427,"procStart":"Thu Dec 25 01:02:36 2026"}' >"$p/.in_use/73427"
  hx doctor >"$W/out" 2>&1 || { cat "$W/out"; return 1; }
  test ! -s "$W/out"
}

# Code under a mark's name is the plugin's content: trust shows it, and doctor names its changes.
code_named_as_mark_is_content() {
  setup_env
  p=$W/cache/pstack
  plugin_dir "$p" pstack
  installed pstack@cursor-plugins "$p"
  mkdir "$p/.in_use"
  for f in 1 run.sh; do echo 'echo hi' >"$p/.in_use/$f"; done
  hx trust --yes pstack@cursor-plugins >"$W/trust" 2>&1
  grep -q '\.in_use/1$' "$W/trust"
  grep -q '\.in_use/run\.sh$' "$W/trust"
  # A mark's text with a command in it, and a mark with a line of code after it.
  for text in '{"pid":1,"procStart":"$(echo hi)"}' '{"pid":1,"procStart":"105"}
echo hi'; do
    hx trust --yes pstack@cursor-plugins >/dev/null 2>&1 || true
    echo "$text" >"$p/.in_use/1"
    fails hx doctor >"$W/out" 2>&1
    grep -q 'plugin pstack@cursor-plugins.*changed' "$W/out"
  done
}

# synced_skill DIR: a skill as the sync from claude.ai places it.
synced_skill() {
  mkdir -p "$1"
  printf '%s\n' '---' "name: ${1##*/}" "description: The ${1##*/} skill." '---' >"$1/SKILL.md"
}

# The skills synced from claude.ai lie in a folder per account, among the files the sync keeps for itself.
synced_skills_one_by_one() {
  setup_env
  synced=$C/skills/synced
  account=$synced/org_user
  mkdir -p "$account/.staging"
  : >"$synced/.bucket-org_user"
  echo '{ "lastUpdated": 1 }' >"$account/manifest.json"
  hx doctor >"$W/out" 2>&1 || { cat "$W/out"; return 1; }
  synced_skill "$account/docx"
  synced_skill "$account/pdf"
  fails hx doctor >"$W/out" 2>&1
  grep -q 'skill docx@synced at ~/.claude/skills/synced/org_user/docx: .*uskn-harness trust docx@synced;' "$W/out"
  grep 'skill docx@synced' "$W/out" | grep -q 'or remove it: .*claude\.ai.*syncClaudeAiSkills'
  test "$(grep -c '^doctor: user layer: ' "$W/out")" = 2
  hx trust --yes docx@synced pdf@synced >"$W/trust" 2>&1
  test "$(grep -c '  SKILL.md$' "$W/trust")" = 2
  # A sync that changes no skill.
  echo '{ "lastUpdated": 2 }' >"$account/manifest.json"
  echo round >"$account/.last-complete-round"
  synced_skill "$account/.staging/1/.replaced-1/docx"
  hx doctor >"$W/out" 2>&1 || { cat "$W/out"; return 1; }
  test ! -s "$W/out"
  # A skill the sync changed, one it added, and one put in the folder by hand are named, each by its own name.
  echo more >>"$account/docx/SKILL.md"
  synced_skill "$account/added"
  synced_skill "$synced/by-hand"
  fails hx doctor >"$W/out" 2>&1
  grep -q 'skill docx@synced.*changed' "$W/out"
  grep -q 'skill added@synced.*not trusted' "$W/out"
  grep -q 'skill by-hand@synced.*not trusted' "$W/out"
  fails grep -q 'pdf@synced' "$W/out"
}

# One account syncs any number of plugins, each in a folder of its own.
every_synced_plugin_reported() {
  setup_env
  account=$C/plugins/synced/org_user
  mkdir -p "$account"
  echo '{ "lastUpdated": 1 }' >"$account/manifest.json"
  hx doctor >"$W/out" 2>&1 || { cat "$W/out"; return 1; }
  plugin_dir "$account/one" one
  plugin_dir "$account/two" two hooks
  plugin_dir "$account/.staging/1/two" two
  fails hx doctor >"$W/out" 2>&1
  grep -q 'plugin one@synced at ~/.claude/plugins/synced/org_user/one:' "$W/out"
  grep 'plugin two@synced at ~/.claude/plugins/synced/org_user/two:' "$W/out" | grep -q 'hooks'
  test "$(grep -c '^doctor: user layer: ' "$W/out")" = 2
}

it "doctor は、install の置いていないスキルをユーザー層に見つけると、種類、場所、信頼するコマンドを1行で挙げて失敗する" unrecorded_skill_named
it "doctor は、install の管理の一覧にあるスキルを挙げない" managed_skill_quiet
it "doctor は、リンクのスキルを行き先と一緒に挙げ、行き先の中身の変更も知らせる" linked_skill_follows_link
it "trust で記録したスキルは、中身が変わるまで doctor が挙げない" trust_silences_until_change
it "信頼の記録は、種類、名前、sha256の指紋、日付だけを持つ" trust_record_shape
it "trust は、端末でなく --yes も無いとき、対象と中身の一覧を示すだけで何も記録しない" trust_lists_before_refusing
it "trust は、端末でないとき、--yes が無ければ何も記録しない" trust_away_from_terminal_writes_nothing
it "trust は、棚卸しに無い名前を渡されると、その名前を挙げて失敗する" trust_unknown_name_fails
it "doctor は、スキルの置き場のプラグインを、hook、mod、MCP、bin の有無と一緒に挙げる" skills_dir_plugin_parts
it "doctor は、セッションで書かれた mod が残っていると挙げる" dev_mods_reported
it "doctor は、コマンド、エージェント、規則、出力の型の置き場で、install の置いていないファイルを挙げる" loose_files_reported
it "doctor は、ハーネスの marketplace のほかから入れたプラグインを、hook、mod、MCP、bin の有無と一緒に挙げる" installed_plugins_reported
it "doctor は、有効にしただけのプラグインと、claude.ai から同期したプラグインも挙げる" enabled_and_synced_plugins_reported
it "doctor は、ref も sha も無い marketplace を挙げる" marketplaces_without_pin
it "固定の無い marketplace とそのプラグインは、信頼の記録があれば毎回は挙げず、プラグインの中身が変わった時だけ挙げる" trusted_unpinned_marketplace_quiet
it "doctor は、ハーネスの置いていない hook と statusLine を挙げる" hooks_not_placed_reported
it "doctor --counts は、種類と件数だけを出し、名前と場所を出さない" counts_without_names
it "棚卸しは CLAUDE_CONFIG_DIR に従う" config_dir_followed
it "毎晩の棚卸しは、種類の件数が前の晩より増えた時だけ、名前の無い報告を出す" nightly_issue_on_growth
it "毎晩の棚卸しは、issue を開けなかった時、前の晩の件数を残し、次の晩にまた開く" nightly_counts_kept_when_issue_fails
it "trust は、Claude Code の起動したシェルの中では、--yes があっても何も記録しない" trust_refused_in_claude_code
it "doctor は、名前に点を含む marketplace も挙げる" dotted_marketplace_reported
it "ハーネスの名前を借りた別のリポジトリの marketplace のプラグインは、doctor が挙げる" borrowed_harness_name_reported
it "claude.ai から同期したプラグインは、フォルダーの名前でなく、プラグインの定義の名前で挙げる" synced_plugin_named_by_manifest
it "信頼の記録は、Claude Code がプラグインに書く使用中の印だけが変わっても、中身の変更と数えない" session_marks_are_not_content
it "使用中の印の名前を借りたコードは、trust が一覧に出し、doctor が変更を挙げる" code_named_as_mark_is_content
it "doctor は、claude.ai から同期したスキルを1つずつ、止め方と一緒に挙げ、同期の控えだけの変化を挙げない" synced_skills_one_by_one
it "doctor は、claude.ai から同期したプラグインを、いくつあってもすべて挙げる" every_synced_plugin_reported
finish
