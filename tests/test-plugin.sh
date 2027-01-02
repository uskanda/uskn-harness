#!/bin/sh
# INV-10 and the plugin: the marketplace, the plugin's skills, and what the plugin must not carry.
# The tests quote shell text, so `$` inside single quotes is meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
# shellcheck source=tests/json-lib.sh
. "$(dirname "$0")/json-lib.sh"

PLUGIN="$ROOT/plugin"
MANIFEST="$PLUGIN/.claude-plugin/plugin.json"
MARKETPLACE="$ROOT/.claude-plugin/marketplace.json"
SKILLS="spec ok japanese-writing japanese-audit english-writing agent-docs tdd ui gitlab-mr
switch-base sync-base rebase cleanup-merged release mr mr-main mr-qa merge-develop switch-develop-branch"
# The git routines that read the repository's branch model, and the aliases that only name another skill.
BRANCH_SKILLS="switch-base sync-base rebase cleanup-merged release mr mr-main mr-qa"
ALIASES="merge-develop:sync-base switch-develop-branch:switch-base"
# The git routines the model may start on its own; the rest wait for a person.
MODEL_GIT_SKILLS="switch-base sync-base"
VERSIONS="$ROOT/versions.txt"

# frontmatter FILE KEY: print the value of KEY in the YAML front matter of FILE.
frontmatter() {
  awk -v k="$2" '
    NR == 1 { if ($0 != "---") exit; next }
    $0 == "---" { exit }
    index($0, k ":") == 1 { v = substr($0, length(k) + 2); gsub(/^[ \t]+|[ \t]+$/, "", v); print v; exit }
  ' "$1"
}

no_hooks() {
  test -f "$MANIFEST"
  if json_paths "$MANIFEST" | grep -q '^hooks'; then
    echo "the manifest declares hooks"
    return 1
  fi
  test ! -e "$PLUGIN/hooks"
  # Nothing else that runs on its own or lands on the agent's PATH.
  test ! -e "$PLUGIN/bin"
  test ! -e "$PLUGIN/.mcp.json"
  if json_paths "$MANIFEST" | grep -q -e '^mcpServers' -e '^lspServers' -e '^monitors'; then
    echo "the manifest declares servers or monitors"
    return 1
  fi
}

validates() {
  command -v claude >/dev/null 2>&1 || { echo "claude is missing; run make setup"; return 1; }
  claude plugin validate "$PLUGIN"
  claude plugin validate "$ROOT"
}

marketplace_points_here() {
  test -f "$MARKETPLACE"
  name=$(json_values "$MANIFEST" name)
  test -n "$name"
  json_has "$MARKETPLACE" 'plugins[].name' "$name"
  json_has "$MARKETPLACE" 'plugins[].source' ./plugin
  # The one plugin with a path in this repository is the harness's; every other entry is an external plugin.
  test "$(json_values "$MARKETPLACE" 'plugins[].source' | wc -l)" -eq 1
}

# The external plugins the marketplace lists are those of the version list (kinds plugin, optional, and trial), at
# the same commit. The harness's plugin depends on each `plugin`, so installing it brings them, and on no other: a
# person installs an optional plugin or a trial by hand.
external_plugins_pinned() {
  harness=$(json_values "$MANIFEST" name)
  listed=$(awk '$1 == "plugin" || $1 == "optional" || $1 == "trial"' "$VERSIONS" | wc -l)
  test "$(awk '$1 == "plugin"' "$VERSIONS" | wc -l)" -ge 1
  test "$(json_values "$MARKETPLACE" 'plugins[].name' | grep -cvx "$harness")" -eq "$listed"
  test "$(json_values "$MARKETPLACE" 'plugins[].source.sha' | wc -l)" -eq "$listed"
  awk '$1 == "plugin" || $1 == "optional" || $1 == "trial" { print $1, $2, $3 }' "$VERSIONS" | while read -r kind name sha; do
    json_has "$MARKETPLACE" 'plugins[].name' "$name" || { echo "the marketplace does not list $name"; exit 1; }
    json_has "$MARKETPLACE" 'plugins[].source.sha' "$sha" || { echo "the marketplace does not pin $name at $sha"; exit 1; }
    if [ "$kind" = plugin ]; then
      json_has "$MARKETPLACE" 'plugins[].dependencies[]' "$name" || { echo "the harness's plugin does not depend on $name"; exit 1; }
    elif json_has "$MARKETPLACE" 'plugins[].dependencies[]' "$name"; then
      echo "the harness's plugin depends on $name, which a person installs by hand"
      exit 1
    fi
  done
}

listed_skills() {
  found=$(cd "$PLUGIN/skills" && for d in */; do printf '%s\n' "${d%/}"; done | sort)
  # shellcheck disable=SC2086
  want=$(printf '%s\n' $SKILLS | sort)
  test "$found" = "$want" || { printf 'skills: %s\n' "$found"; return 1; }
}

skills_well_formed() {
  for d in "$PLUGIN"/skills/*/; do
    f="${d}SKILL.md"
    test -f "$f" || { echo "no SKILL.md in $d"; return 1; }
    test "$(frontmatter "$f" name)" = "$(basename "$d")" || { echo "name differs in $f"; return 1; }
    test -n "$(frontmatter "$f" description)" || { echo "no description in $f"; return 1; }
    test "$(wc -l <"$f")" -le 500 || { echo "over 500 lines: $f"; return 1; }
  done
}

# textlint starts `node` by name; the one install puts in the user layer is found only through PATH.
textlint_command_finds_node() {
  f="$PLUGIN/skills/japanese-writing/SKILL.md"
  line=$(grep 'textlint --config' "$f")
  test -n "$line"
  case $line in
    *'PATH="$HOME/.claude/uskn-harness/tools/bin:$PATH" textlint --config'*) ;;
    *) echo "the tools folder is not put on PATH: $line"; return 1 ;;
  esac
}

# The Japanese skill keeps the field's own terms, katakana or not, and a revision keeps the text's facts and style.
japanese_writing_keeps_terms() {
  f="$PLUGIN/skills/japanese-writing/SKILL.md"
  grep -qF "Use the term the field's readers already use" "$f"
  grep -qF 'バックアップ, not 控え' "$f"
  # The old rule, which put every ordinary word before every loanword.
  fails grep -qF 'Prefer ordinary Japanese words to katakana loanwords when an ordinary word exists' "$f"
  grep -qx '## Revising' "$f"
  grep -qF 'numbers, conditions, negations, and certainty' "$f"
}

# Text that keeps です・ます has its own settings: they accept that form and report である, and the default does the reverse.
textlint_settings_for_both_forms() {
  d="$PLUGIN/skills/japanese-writing"
  grep -qF '`textlintrc-desumasu.json`' "$d/SKILL.md"
  w=$(mktemp -d "${TMPDIR:-/tmp}/textlint.XXXXXX")
  printf '設定を保存します。\n' > "$w/desumasu.md"
  printf '設定を保存するのは所有者である。\n' > "$w/dearu.md"
  textlint --config "$d/textlintrc-desumasu.json" "$w/desumasu.md"
  fails textlint --config "$d/textlintrc-desumasu.json" "$w/dearu.md"
  textlint --config "$d/textlintrc.json" "$w/dearu.md"
  fails textlint --config "$d/textlintrc.json" "$w/desumasu.md"
  rm -rf "$w"
}

# The audit skill is written in Japanese, so it passes the settings of the writing skill. It leaves writing new text to
# that skill, and the two agree that an established term stays.
japanese_audit_follows_the_writing_skill() {
  f="$PLUGIN/skills/japanese-audit/SKILL.md"
  textlint --config "$PLUGIN/skills/japanese-writing/textlintrc.json" "$f"
  grep -qF '`japanese-writing`' "$f"
  grep -qF '| 控え | バックアップ' "$f"
  grep -qF '`japanese-audit`' "$PLUGIN/skills/japanese-writing/SKILL.md"
}

# A merge request opens ready for review; the draft option is for one that still has a question or planned work.
gitlab_mr_ready_unless_work_remains() {
  f="$PLUGIN/skills/gitlab-mr/SKILL.md"
  # The command every merge request starts from does not carry the draft option.
  if awk '/^ *```/ { fence = !fence; next } fence' "$f" | grep -q 'merge_request\.draft'; then
    echo "the push command makes every merge request a draft"
    return 1
  fi
  grep -q 'ready for review' "$f"
  line=$(grep 'Add `-o merge_request\.draft`' "$f")
  case $line in
    *remains*) ;;
    *) echo "the draft option is not tied to what remains: $line"; return 1 ;;
  esac
}

# The routines that open a pull or merge request themselves tie the draft mark to what remains, as `mr` does.
mr_skills_draft_when_work_remains() {
  for s in mr mr-main mr-qa; do
    tr '\n' ' ' <"$PLUGIN/skills/$s/SKILL.md" | tr -s ' ' |
      grep -q 'Mark it draft only when a question for the owner or planned work remains' ||
      { echo "$s does not say when to open a draft"; return 1; }
  done
}

# A shell variable is gone in the agent's next Bash call, and a compound git command runs inside the sandbox without
# its sign-in, so the git routines give one plain command each. cleanup-merged's filter is the one exception, and
# says so: it keeps the long-lived branches off the list of what is deleted.
git_skills_plain_commands() {
  for s in $BRANCH_SKILLS gitlab-mr; do
    f="$PLUGIN/skills/$s/SKILL.md"
    if [ "$s" = cleanup-merged ]; then
      grep -q 'exception to the one-plain-command rule' "$f" || { echo "$s does not name its exception"; return 1; }
      continue
    fi
    if grep -nE '\$\(|`[A-Z]+=|"\$[A-Z]+"|&&|`git [^`]* \| ' "$f"; then
      echo "$s has a compound command or a shell variable"
      return 1
    fi
  done
}

# aliases: each alias is for a person only and names the skill it runs.
aliases_name_their_target() {
  for pair in $ALIASES; do
    f="$PLUGIN/skills/${pair%%:*}/SKILL.md"
    test "$(frontmatter "$f" disable-model-invocation)" = true || { echo "the model can start ${pair%%:*}"; return 1; }
    grep -q "\`${pair#*:}\`" "$f" || { echo "${pair%%:*} does not name ${pair#*:}"; return 1; }
  done
}

# A mod is a plugin whose hooks/hooks.json names a hooks module under `modules`; none may be anywhere in the plugin.
no_mods() {
  test -d "$PLUGIN"
  if find "$PLUGIN" -name hooks.json | grep -q .; then
    echo "the plugin carries a hooks.json"
    return 1
  fi
  if json_paths "$MANIFEST" | grep -q -e '^hooks' -e '^modules'; then
    echo "the manifest declares hooks or modules"
    return 1
  fi
}

# The section that finds the branches reads the same in every skill that has it.
branch_model_section() {
  awk '/^## Branches$/ { on = 1; print; next } /^## / { on = 0 } on' "$1"
}

branch_model_same_everywhere() {
  first=
  for s in $BRANCH_SKILLS; do
    f="$PLUGIN/skills/$s/SKILL.md"
    sec=$(branch_model_section "$f")
    test -n "$sec" || { echo "$s has no Branches section"; return 1; }
    grep -q 'Branch model' "$f"
    if [ -z "$first" ]; then first=$sec; continue; fi
    test "$sec" = "$first" || { echo "the Branches section of $s differs"; return 1; }
  done
}

git_skills_invocation() {
  for s in $BRANCH_SKILLS merge-develop switch-develop-branch; do
    v=$(frontmatter "$PLUGIN/skills/$s/SKILL.md" disable-model-invocation)
    case " $MODEL_GIT_SKILLS " in
      *" $s "*) test "$v" != true || { echo "the model cannot start $s"; return 1; } ;;
      *) test "$v" = true || { echo "the model can start $s"; return 1; } ;;
    esac
  done
}

# The UI skill checks the changed screen files with the pinned detector, and says what each exit status means.
ui_runs_detector() {
  skill="$PLUGIN/skills/ui/SKILL.md"
  grep -q 'impeccable detect' "$skill"
  grep -q 'IMPECCABLE_NO_UPDATE_CHECK=1' "$skill"
  for status in 0 1 2; do grep -q "\`$status\`" "$skill" || { echo "exit status $status is not explained"; return 1; }; done
  grep -q '^user-npm impeccable ' "$VERSIONS"
}

# The skill-trigger cases (README「スキルが呼ばれるかの試験」): for spec, tdd, and japanese-writing, three requests
# that should start the skill and two that should not, each graded only by whether the transcript has the Skill call.
skill_trigger_cases() {
  for s in spec tdd japanese-writing; do
    calls=0
    skips=0
    for d in "$PLUGIN"/evals/"$s"-call-*/ "$PLUGIN"/evals/"$s"-skip-*/; do
      [ -d "$d" ] || continue
      test -f "$d/prompt.md"
      # The one grader reads the transcript: no judge model.
      test "$(find "$d/graders" -type f | wc -l | tr -d ' ')" = 1
      g=$d/graders/skill.md
      grep -qx 'type: tool_used' "$g"
      grep -qx 'tool: Skill' "$g"
      grep -qF "?$s\"'" "$g"
      fails grep -q 'type: llm' "$d/prompt.md"
      grep -q '^max_turns: [0-9]' "$d/prompt.md"
      # The request is put the way a person would, without the skill's name.
      sed '1,/^---$/d' "$d/prompt.md" >"$TMPDIR/body"
      test -s "$TMPDIR/body"
      fails grep -qi -e "$s" -e 'skill' -e 'スキル' "$TMPDIR/body"
      case $d in
        *-call-*)
          calls=$((calls + 1))
          fails grep -q '^max: 0' "$g"
          ;;
        *)
          skips=$((skips + 1))
          grep -qx 'min: 0' "$g"
          grep -qx 'max: 0' "$g"
          ;;
      esac
    done
    test "$calls" = 3
    test "$skips" = 2
  done
  test "$(find "$PLUGIN/evals" -name prompt.md | wc -l | tr -d ' ')" = 15
}

it "INV-10：プラグインがhookを持たない" no_hooks
it "INV-10：プラグインがmodを持たない" no_mods
it "プラグインの定義が、Claude Codeの検証のコマンドを通る" validates
it "marketplaceの定義が、このリポジトリのプラグインを指している" marketplace_points_here
it "プラグインが、19のスキルを含む" listed_skills
it "スキルはどれも、名前と説明を持ち、500行以内である" skills_well_formed
it "日本語の文章のスキルのtextlintのコマンドは、ユーザー層の道具のフォルダーを PATH の先頭に置く" textlint_command_finds_node
it "日本語の文章のスキルは、定着した用語を和語に言い換えさせず、直すときに事実と文体を保たせる" japanese_writing_keeps_terms
it "日本語の文章のスキルは、である調とです・ます調のそれぞれに、もう一方の文体を指摘するtextlintの設定を持つ" textlint_settings_for_both_forms
it "日本語の監査のスキルは、日本語の文章のスキルの規則に合格し、用語の決まりがそろっている" japanese_audit_follows_the_writing_skill
it "GitLabのMRのスキルは、確認点か残りの作業があるときだけ、draftのオプションを付けさせる" gitlab_mr_ready_unless_work_remains
it "MRとPRを作るスキルは、確認点か残りの作業があるときだけ、draftで出させる" mr_skills_draft_when_work_remains
it "gitのスキルは、1つの単独のコマンドだけを使い、例外の cleanup-merged は例外であることを書く" git_skills_plain_commands
it "marketplaceは、版の一覧で固定した外部のプラグインを同じコミットで載せ、ハーネスのプラグインは plugin の項目だけに依存する" external_plugins_pinned
it "別名のスキルは、人だけが呼べ、呼び先のスキルを名指す" aliases_name_their_target
it "uiのスキルは、変えた画面のファイルに、版を固定したimpeccable detectをかけ、終了コードの意味を書く" ui_runs_detector
it "ブランチを決める節は、それを持つgitのスキルのどれでも同じ文面である" branch_model_same_everywhere
it "gitのスキルは、switch-base と sync-base だけをモデルが呼べ、ほかは人だけが呼べる" git_skills_invocation
it "スキルが呼ばれるかの試験は、spec、tdd、japanese-writing ごとに、呼ばれるべき依頼3件と呼ばれてはいけない依頼2件を、会話の記録だけで判定する" skill_trigger_cases
finish
