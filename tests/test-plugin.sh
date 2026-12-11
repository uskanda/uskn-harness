#!/bin/sh
# INV-10 and the plugin: the marketplace, the plugin's skills, and what the plugin must not carry.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
# shellcheck source=tests/json-lib.sh
. "$(dirname "$0")/json-lib.sh"

PLUGIN="$ROOT/plugin"
MANIFEST="$PLUGIN/.claude-plugin/plugin.json"
MARKETPLACE="$ROOT/.claude-plugin/marketplace.json"
SKILLS="spec ok japanese-writing english-writing agent-docs tdd ui gitlab-mr"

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
  test "$(json_values "$MARKETPLACE" 'plugins[].name' | wc -l)" -eq 1
}

eight_skills() {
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

it "INV-10：プラグインがhookを持たない" no_hooks
it "プラグインの定義が、Claude Codeの検証のコマンドを通る" validates
it "marketplaceの定義が、このリポジトリのプラグインを指している" marketplace_points_here
it "プラグインが、8つのスキルを含む" eight_skills
it "スキルはどれも、名前と説明を持ち、500行以内である" skills_well_formed
finish
