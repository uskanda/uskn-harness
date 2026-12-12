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

settings_deny_hook_bypass() {
  for s in "$TEMPLATE/.claude/settings.json" "$ROOT/.claude/settings.json"; do
    # Git takes any unambiguous abbreviation of --no-verify.
    denied "$s" "git push --no-verif"
    denied "$s" "git push origin feature --no-v"
    denied "$s" "git -C repo push --no-verif origin feature"
    # Pointing git at another hooks folder skips the hook as well.
    denied "$s" "git -c core.hooksPath=/dev/null push"
    denied "$s" "git config core.hooksPath /dev/null"
    fails denied "$s" "git push origin feature"
    fails denied "$s" "git push -u origin feature"
  done
}

# The agent does not edit the hook that checks its pushes.
settings_deny_hook_edit() {
  for s in "$TEMPLATE/.claude/settings.json" "$ROOT/.claude/settings.json"; do
    grep -q '^[[:space:]]*"Edit(\./\.githooks/\*\*)",\{0,1\}[[:space:]]*$' "$s" || { echo "no rule in $s"; return 1; }
  done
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

# pushing_repo DIR [CONF-LINES...]: a repository on `main` with one commit, a bare remote `origin` beside it, the
# template's hook enabled, and a Makefile whose verify runs DIR/check.sh (which does nothing until a test writes it).
pushing_repo() {
  _d=$1
  shift
  git init -q -b main "$_d"
  git -C "$_d" config user.email test@example.invalid
  git -C "$_d" config user.name outer
  git -C "$_d" config commit.gpgsign false
  mkdir -p "$_d/.githooks"
  cp "$TEMPLATE/.githooks/pre-push" "$_d/.githooks/pre-push"
  chmod +x "$_d/.githooks/pre-push"
  printf 'verify:\n\t@sh check.sh\n' >"$_d/Makefile"
  : >"$_d/check.sh"
  if [ $# -gt 0 ]; then printf '%s\n' "$@" >"$_d/harness.conf"; fi
  git -C "$_d" add -A
  git -C "$_d" commit -q -m 最初
  git init -q --bare "$_d.git"
  git -C "$_d" remote add origin "$_d.git"
  git -C "$_d" config core.hooksPath .githooks
}

# The checks and tests of a repository make repositories of their own. Pushed from a linked worktree, they must
# not touch the repository the push came from.
worktree_push_leaves_repo() {
  d=$(scratch)/r
  pushing_repo "$d"
  inner=$(scratch)
  printf '%s\n' "git init -q '$inner/x'" "git -C '$inner/x' config user.name inner" \
    "git -C '$inner/x' config core.bare true" >"$d/check.sh"
  git -C "$d" commit -q -am 検査を書く
  before=$(git -C "$d" rev-parse main)
  git -C "$d" worktree add -q -b feature "$d.wt"
  (cd "$d.wt" && git push -q origin feature) 2>&1
  test "$(git -C "$d" config user.name)" = outer
  test "$(git -C "$d" config core.bare)" = false
  test "$(git -C "$d" rev-parse main)" = "$before"
  test "$(git -C "$d.git" rev-parse feature)" = "$before"
  test "$(git -C "$inner/x" config user.name)" = inner
}

# The same environment reaches a check or a test run that another hook starts.
git_dir_ignored_by_checks() {
  v=$(scratch)/victim
  conf_repo "$v"
  before=$(git -C "$v" rev-parse HEAD)
  # The usual test run.
  t=$(scratch)
  inner=$(scratch)
  printf '%s\n' "git init -q '$inner/x'" "git -C '$inner/x' config user.name inner" >"$t/test-x.sh"
  GIT_DIR="$v/.git" sh "$ROOT/scripts/run-tests.sh" "$t"
  test "$(git -C "$v" config user.name)" = test
  test "$(git -C "$inner/x" config user.name)" = inner
  # The change check, on another repository.
  d=$(scratch)/r
  conf_repo "$d"
  expect "$d" 2
  commit "$d" "テストを書く（赤）"
  calc "$d" 2
  commit "$d" "実装する"
  GIT_DIR="$v/.git" run_check "$d"
  no_findings "$d"
  has "$d" "check-change: base $(git -C "$d" rev-parse main)"
  test "$(git -C "$v" rev-parse HEAD)" = "$before"
  test -z "$(git -C "$v" status --porcelain)"
}

# The hook checks the working tree. It says so when that is not what is pushed.
push_of_other_commit() {
  d=$(scratch)/r
  pushing_repo "$d"
  git -C "$d" checkout -q -b feature
  echo more >"$d/more.txt"
  git -C "$d" add -A
  git -C "$d" commit -q -m 足す
  # Pushing HEAD: no notice.
  (cd "$d" && git push -q origin feature) 2>"$d.err"
  fails grep -q 'not HEAD' "$d.err"
  # Pushing another branch from here: a notice, and the push goes through.
  (cd "$d" && git push -q origin main) 2>"$d.err"
  grep -q '^pre-push: .*not HEAD' "$d.err"
  git -C "$d.git" rev-parse --verify -q main >/dev/null
  # In enforce mode, the same push fails.
  e=$(scratch)/r
  pushing_repo "$e" "mode = enforce"
  git -C "$e" checkout -q -b feature
  echo more >"$e/more.txt"
  git -C "$e" add -A
  git -C "$e" commit -q -m 足す
  fails sh -c 'cd "$1" && git push -q origin main 2>"$1.err"' x "$e"
  grep -q '^pre-push: .*not HEAD' "$e.err"
  fails git -C "$e.git" rev-parse --verify -q main
  (cd "$e" && git push -q origin feature) 2>"$e.err"
}

push_with_uncommitted_changes() {
  d=$(scratch)/r
  pushing_repo "$d"
  (cd "$d" && git push -q origin main) 2>"$d.err"
  fails grep -q 'uncommitted' "$d.err"
  echo stray >"$d/stray.txt"
  git -C "$d" checkout -q -b feature
  (cd "$d" && git push -q origin feature) 2>"$d.err"
  grep -q '^pre-push: .*uncommitted' "$d.err"
  git -C "$d.git" rev-parse --verify -q feature >/dev/null
}

it "INV-07：ひな形のpre-pushのhookが、make verify-fast の後に make verify を呼ぶ" fast_then_verify
it "INV-07：make verify-fast が無いリポジトリでは、ひな形のpre-pushのhookは make verify だけを呼ぶ" verify_only_without_fast
it "INV-07：ひな形の設定が、エージェントの git push --no-verify を拒否する" settings_deny_no_verify
it "INV-07：このリポジトリのpre-pushのhookと設定が、ひな形の内容を含む" repo_contains_template
it "INV-07：設定が、エージェントによるpre-pushのhookのファイルの編集を拒否する" settings_deny_hook_edit
it "INV-07：設定が、--no-verify の省略形と、hookの置き場を差し替える書き方を拒否する" settings_deny_hook_bypass
it "make verify-fast が失敗したとき、pre-pushのhookは make verify を実行せずに失敗する" fast_failure_stops
it "ひな形の設定が、セッションの開始時にpre-pushのhookを有効にする" session_start_enables_hook
it "linked worktreeからのpushで、pre-pushのhookの検証は、元のリポジトリを書き換えない" worktree_push_leaves_repo
it "GIT_DIR が渡されていても、テストの実行と変更の確認は、そのリポジトリを書き換えない" git_dir_ignored_by_checks
it "送るコミットが HEAD と違うとき、pre-pushのhookはそのことを知らせ、enforce では失敗する" push_of_other_commit
it "作業ツリーにコミットしていない変更があるとき、pre-pushのhookはそのことを知らせる" push_with_uncommitted_changes
it "不変条件の節を変えるコミットに Invariant-Change: の行が無いとき、make verify が失敗する" invariant_change_needs_trailer
finish
