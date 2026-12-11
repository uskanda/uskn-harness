#!/bin/sh
# INV-07: the pre-push hook and the settings beside it, in the template and in this repository;
# and the check of the Invariant-Change: line.
# The tests write small shell scripts, so `$` inside single quotes is meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
# shellcheck source=tests/repo-lib.sh
. "$(dirname "$0")/repo-lib.sh"

TEMPLATE="$ROOT/templates/product"

# hook_repo DIR MAKEFILE-LINES...: a git repository whose Makefile is the given lines (recipes use `>` for a tab).
hook_repo() {
  _d=$1
  shift
  git init -q "$_d"
  printf '%s\n' "$@" | sed 's/^>/	/' >"$_d/Makefile"
}

run_hook() {
  (cd "$1" && sh "$TEMPLATE/.githooks/pre-push" origin url </dev/null)
}

fast_then_verify() {
  d=$(scratch)/r
  hook_repo "$d" "verify-fast:" ">@echo fast >>calls" "verify:" ">@echo verify >>calls"
  run_hook "$d"
  test "$(cat "$d/calls")" = "$(printf 'fast\nverify')"
}

verify_only_without_fast() {
  d=$(scratch)/r
  hook_repo "$d" "verify:" ">@echo verify >>calls"
  run_hook "$d"
  test "$(cat "$d/calls")" = verify
}

fast_failure_stops() {
  d=$(scratch)/r
  hook_repo "$d" "verify-fast:" ">@echo fast >>calls; false" "verify:" ">@echo verify >>calls"
  fails run_hook "$d"
  test "$(cat "$d/calls")" = fast
}

# Print the Bash deny rules of a settings file, one pattern per line, without `Bash(` and `)`.
deny_patterns() {
  sed -n 's/^[[:space:]]*"Bash(\(.*\))",\{0,1\}[[:space:]]*$/\1/p' "$1"
}

# denied SETTINGS COMMAND: COMMAND matches a deny rule (a rule's `*` matches any text, as a shell glob does).
denied() {
  deny_patterns "$1" | {
    while IFS= read -r _pat; do
      # shellcheck disable=SC2254
      case $2 in $_pat) exit 0 ;; esac
    done
    exit 1
  }
}

settings_deny_no_verify() {
  s="$TEMPLATE/.claude/settings.json"
  test -n "$(deny_patterns "$s")"
  denied "$s" "git push --no-verify"
  denied "$s" "git push --no-verify origin main"
  denied "$s" "git push origin feature --no-verify"
  denied "$s" "git -C repo push --no-verify"
  fails denied "$s" "git push origin feature"
  fails denied "$s" "git push"
}

# Print the lines of a settings file that carry a value, without a trailing comma.
setting_lines() {
  grep '"' "$1" | sed 's/^[[:space:]]*//; s/,[[:space:]]*$//'
}

repo_contains_template() {
  cmp "$TEMPLATE/.githooks/pre-push" "$ROOT/.githooks/pre-push"
  setting_lines "$TEMPLATE/.claude/settings.json" | while read -r line; do
    setting_lines "$ROOT/.claude/settings.json" | grep -qxF "$line" || { echo "missing: $line"; exit 1; }
  done
}

# Print the command of the SessionStart hook in a settings file, unescaped.
session_start_command() {
  awk '/"SessionStart"/ { on = 1 } on && /"command":/ { print; exit }' "$1" |
    sed 's/^[[:space:]]*"command":[[:space:]]*"\(.*\)"[[:space:]]*,\{0,1\}$/\1/; s/\\"/"/g'
}

session_start_enables_hook() {
  d=$(scratch)/r
  git init -q "$d"
  cmd=$(session_start_command "$TEMPLATE/.claude/settings.json")
  test -n "$cmd"
  (cd "$(scratch)" && CLAUDE_PROJECT_DIR=$d sh -c "$cmd")
  test "$(git -C "$d" config core.hooksPath)" = .githooks
  test -x "$TEMPLATE/.githooks/pre-push"
}

# A repository whose AGENTS.md has a Hard constraints section, on branch feature.
agents_repo() {
  _d=$1
  conf_repo "$_d"
  git -C "$_d" checkout -q main
  printf '%s\n' "# x" "" "## Hard constraints" "" "- INV-01: one." "" "## Tests" "" "text" >"$_d/AGENTS.md"
  commit "$_d" "AGENTS.md を足す"
  git -C "$_d" checkout -q feature
  git -C "$_d" merge -q --ff-only main
}

invariant_change_needs_trailer() {
  d=$(scratch)/r
  agents_repo "$d"
  awk '{ print } /^- INV-01:/ { print "- INV-02: two." }' "$d/AGENTS.md" >"$d/AGENTS.new"
  mv "$d/AGENTS.new" "$d/AGENTS.md"
  commit "$d" "不変条件を足す"
  fails sh "$ROOT/scripts/check-invariant-change.sh" "$d"
  git -C "$d" commit -q --amend --no-verify -m "不変条件を足す" -m "Invariant-Change: INV-02"
  sh "$ROOT/scripts/check-invariant-change.sh" "$d"
  # Text outside the section needs no line.
  echo "more" >>"$d/AGENTS.md"
  commit "$d" "Testsの節を直す"
  sh "$ROOT/scripts/check-invariant-change.sh" "$d"
  # make verify runs the check.
  (cd "$ROOT" && make -n verify) | grep -q 'check-invariant-change.sh'
}

it "INV-07：ひな形のpre-pushのhookが、make verify-fast の後に make verify を呼ぶ" fast_then_verify
it "INV-07：make verify-fast が無いリポジトリでは、ひな形のpre-pushのhookは make verify だけを呼ぶ" verify_only_without_fast
it "INV-07：ひな形の設定が、エージェントの git push --no-verify を拒否する" settings_deny_no_verify
it "INV-07：このリポジトリのpre-pushのhookと設定が、ひな形の内容を含む" repo_contains_template
it "make verify-fast が失敗したとき、pre-pushのhookは make verify を実行せずに失敗する" fast_failure_stops
it "ひな形の設定が、セッションの開始時にpre-pushのhookを有効にする" session_start_enables_hook
it "不変条件の節を変えるコミットに Invariant-Change: の行が無いとき、make verify が失敗する" invariant_change_needs_trailer
finish
