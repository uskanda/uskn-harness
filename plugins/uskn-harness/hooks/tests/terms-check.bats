#!/usr/bin/env bats
# Tests for hooks/scripts/terms-check.sh (spec: terminology-guard).
# The fixture is a small git repo with its own glossary, common-word list and source files.
SCRIPT="$BATS_TEST_DIRNAME/../scripts/terms-check.sh"

setup() {
  # CI runs `make verify VERIFY_STRICT=1`, which reaches this file's environment; tests that want strictness set it.
  unset VERIFY_STRICT
  export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@x GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@x
  export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
  R="$BATS_TEST_TMPDIR/repo"; mkdir -p "$R/docs" "$R/openspec" "$R/bin"
  export CLAUDE_PROJECT_DIR="$R"
  export USKN_HARNESS_DIR="$(cd "$BATS_TEST_DIRNAME/../../../.." && pwd)"
  export USKN_COMMON_WORDS="$R/common-words.txt"
  printf 'コマンド\nファイル\n' > "$USKN_COMMON_WORDS"
  cat > "$R/openspec/glossary.yml" <<'YAML'
version: 1
terms:
  - term: "ハーネス"
    definition: "土台。"
    aliases: ["ハーネス基盤"]
    en: "harness"
YAML
  printf '#!/usr/bin/env bash\necho real\n' > "$R/bin/real-script.sh"; chmod +x "$R/bin/real-script.sh"
  printf 'VERIFY_TOKEN=1\n' > "$R/Makefile"
  ( cd "$R" && git init -q -b main && git add -A && git commit -qm init )
}

cli() { ( cd "$R" && "$SCRIPT" "$@" ); }   # CLI mode reads the repository it runs in, as make verify does
hook() { jq -c -n --arg f "$1" --arg cwd "$R" '{session_id:"s", cwd:$cwd, hook_event_name:"PostToolUse", tool_name:"Write", tool_input:{file_path:$f}, tool_response:{}}' | "$SCRIPT"; }
ctx() { echo "$output" | jq -r '.hookSpecificOutput.additionalContext'; }
# path_without_python: a directory of links to everything on PATH except python3, for a machine without it
path_without_python() {
  local farm="$BATS_TEST_TMPDIR/nopython" d
  mkdir -p "$farm"
  local IFS=:
  for d in $PATH; do [ -d "$d" ] && ln -s "$d"/* "$farm"/ 2>/dev/null; done   # first match wins
  rm -f "$farm"/python3*
  printf '%s' "$farm"
}

@test "a backticked name that exists as a path, a path element, or in a tracked file passes" {
  printf '# t\n\n`bin/real-script.sh` と `Makefile` と `VERIFY_TOKEN` と `docs` を使う。\n' > "$R/docs/ok.md"
  run cli "$R/docs/ok.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
}

@test "a backticked name that exists nowhere is reported and fails in CLI mode" {
  printf '# t\n\n設定は `harness.yaml` に置く。\n' > "$R/docs/ng.md"
  run cli "$R/docs/ng.md"
  [ "$status" -ne 0 ]
  [[ "$output" == *"harness.yaml"* ]] || false
}

@test "placeholders, assignments and version examples are not names" {
  printf '# t\n\n`<name>` と `KEY=value` と `v26.09.1` と `vYY.MM.X` を書く。\n' > "$R/docs/ph.md"
  run cli "$R/docs/ph.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
}

@test "the allowlist silences a name that is real but lives outside the repository" {
  printf 'timeout.exe\n' > "$R/openspec/known-names.txt"
  printf '# t\n\nWindowsの `timeout.exe` は別物である。\n' > "$R/docs/ext.md"
  run cli "$R/docs/ext.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
}

@test "a katakana word that is in neither list is reported; glossary and common words are not" {
  printf '# t\n\nハーネスのコマンドはファイルを読む。\n' > "$R/docs/known.md"
  run cli "$R/docs/known.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
  printf '# t\n\nこのフレームワークはコマンドを読む。\n' > "$R/docs/new.md"
  run cli "$R/docs/new.md"
  [ "$status" -ne 0 ]
  [[ "$output" == *"フレームワーク"* ]] || false
}

@test "a term listed as an alias is reported with the spelling to use" {
  printf '# t\n\nハーネス基盤を導入する。\n' > "$R/docs/alias.md"
  run cli "$R/docs/alias.md"
  [ "$status" -ne 0 ]
  [[ "$output" == *"ハーネス基盤"* ]] || false; [[ "$output" == *"ハーネス"* ]] || false
}

@test "quoted terms are checked, code blocks and English files are not" {
  printf '# t\n\n「未知概念」と書く。\n' > "$R/docs/q.md"
  run cli "$R/docs/q.md"
  [ "$status" -ne 0 ]; [[ "$output" == *"未知概念"* ]] || false
  printf '# t\n\n```\nハーネス基盤 `harness.yaml` 「未知概念」\n```\n' > "$R/docs/fence.md"
  run cli "$R/docs/fence.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
}

@test "hook mode returns additionalContext and never blocks" {
  printf '# t\n\n設定は `harness.yaml` に置く。\n' > "$R/docs/ng2.md"
  run hook "$R/docs/ng2.md"
  [ "$status" -eq 0 ]
  echo "$output" | jq -e '.hookSpecificOutput.hookEventName == "PostToolUse"' >/dev/null
  echo "$output" | jq -e '.decision == null and .hookSpecificOutput.permissionDecision == null' >/dev/null
  ctx | grep -q "harness.yaml"
}

@test "hook mode is silent for a clean file, a non-markdown file, and a missing file" {
  printf '# t\n\n`Makefile` を読む。\n' > "$R/docs/clean.md"
  run hook "$R/docs/clean.md"; [ "$status" -eq 0 ]; [ -z "$output" ]
  # a Japanese comment with an unknown katakana word and a missing name: reported if the file were checked
  printf 'const x = 1; // このフレームワークは `harness.yaml` を読む。日本語のコメントである。\n' > "$R/docs/code.ts"
  run hook "$R/docs/code.ts"; [ "$status" -eq 0 ]; [ -z "$output" ]
  run hook "$R/docs/gone.md"; [ "$status" -eq 0 ]; [ -z "$output" ]
}

@test "hook mode reads the glossary at the git root of cwd, not at CLAUDE_PROJECT_DIR (a worktree)" {
  WT="$BATS_TEST_TMPDIR/wt"; mkdir -p "$WT/docs" "$WT/openspec"
  cp "$R/openspec/glossary.yml" "$WT/openspec/glossary.yml"
  printf '  - term: "ワークツリー"\n    definition: "作業場所。"\n    aliases: []\n    en: "worktree"\n' >> "$WT/openspec/glossary.yml"
  ( cd "$WT" && git init -q -b main && git add -A && git commit -qm init )
  printf '# t\n\nこの文書はワークツリーで書く。日本語の文章である。\n' > "$WT/docs/a.md"
  run bash -c "jq -c -n --arg f '$WT/docs/a.md' --arg cwd '$WT' '{session_id:\"s\", cwd:\$cwd, tool_name:\"Write\", tool_input:{file_path:\$f}}' | '$SCRIPT'"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  # CLI mode (make verify in the worktree) reads the same glossary, whatever CLAUDE_PROJECT_DIR says
  run bash -c "cd '$WT' && '$SCRIPT' docs/a.md"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "hook mode checks .md only, as hooks.json's if does: .markdown is silent" {
  printf '# t\n\n設定は `harness.yaml` に置く。\n' > "$R/docs/ng.markdown"
  run hook "$R/docs/ng.markdown"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  cp "$R/docs/ng.markdown" "$R/docs/ng.md"
  run hook "$R/docs/ng.md"
  ctx | grep -q "harness.yaml"
}

@test "a tracked binary or non-UTF-8 file does not stop the check: CLI mode still reports and fails" {
  printf '\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\xff\xfe' > "$R/docs/logo.png"
  printf 'caf\xe9 au lait\n' > "$R/docs/latin1.txt"
  ( cd "$R" && git add -A && git commit -qm binaries )
  printf '# t\n\n設定は `harness.yaml` に置く。\n' > "$R/docs/ng.md"
  run cli "$R/docs/ng.md"
  [ "$status" -ne 0 ]
  [[ "$output" == *"harness.yaml"* ]] || false
}

@test "a crash of the check fails CLI mode and stays silent in hook mode" {
  fb="$BATS_TEST_TMPDIR/fakepy"; mkdir -p "$fb"
  printf '#!/usr/bin/env bash\necho "Traceback (most recent call last): boom" >&2\nexit 1\n' > "$fb/python3"; chmod +x "$fb/python3"
  printf '# t\n\n`Makefile` を読む。\n' > "$R/docs/clean.md"
  PATH="$fb:$PATH" run cli "$R/docs/clean.md"
  [ "$status" -ne 0 ]
  [[ "$output" == *"Traceback"* ]] || false
  PATH="$fb:$PATH" run hook "$R/docs/clean.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
}

@test "without python3: skipped by default, a failure under VERIFY_STRICT=1, silent in hook mode" {
  P="$(path_without_python)"
  printf '# t\n\n設定は `harness.yaml` に置く。\n' > "$R/docs/ng.md"
  PATH="$P" run cli "$R/docs/ng.md"
  [ "$status" -eq 0 ]
  VERIFY_STRICT=1 PATH="$P" run cli "$R/docs/ng.md"
  [ "$status" -ne 0 ]
  [[ "$output" == *"VERIFY_STRICT"* ]] || false
  VERIFY_STRICT=1 PATH="$P" run hook "$R/docs/ng.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
}

@test "USKN_SKIP_TERMS=1 and a repository without a glossary keep the name check working" {
  printf '# t\n\n設定は `harness.yaml` に置く。ハーネス基盤も書く。\n' > "$R/docs/skip.md"
  USKN_SKIP_TERMS=1 run cli "$R/docs/skip.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
  rm "$R/openspec/glossary.yml"
  run cli "$R/docs/skip.md"
  [ "$status" -ne 0 ]
  [[ "$output" == *"harness.yaml"* ]] || false; [[ "$output" != *"ハーネス基盤"* ]] || false
}

@test "USKN_SKIP_TERMS=1 in hook mode still reads the whole hook input, so the writer never gets a broken pipe" {
  printf '%*s' 1000000 '' > "$BATS_TEST_TMPDIR/big"
  run bash -c 'set -o pipefail; cat "$1" | USKN_SKIP_TERMS=1 "$2"' _ "$BATS_TEST_TMPDIR/big" "$SCRIPT"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "an untracked entry that is neither a file nor a directory does not make a name real (the sandbox's /dev/null overlays)" {
  mkfifo "$R/.mcp.json"
  printf '# 被せたファイル\n\n追跡していない通常のファイル `notes.txt` は実在とみなす。\n通常のファイルでない `.mcp.json` は実在とみなさない。\n' > "$R/docs/overlay.md"
  printf 'x\n' > "$R/notes.txt"
  run cli docs/overlay.md
  [ "$status" -eq 1 ]
  [[ "$output" == *".mcp.json"* ]] || false
  [[ "$output" != *"notes.txt"* ]] || false
}

# ---- the git root of each file (spec: terminology-guard). Repository b has a glossary term that a does not.
repo_b() {
  B="$BATS_TEST_TMPDIR/b"; mkdir -p "$B/docs" "$B/openspec"
  cat > "$B/openspec/glossary.yml" <<'YAML'
version: 1
terms:
  - term: "スキーマ"
    definition: "形。"
    aliases: []
    en: "schema"
YAML
  printf 'b.conf\n' > "$B/openspec/known-names.txt"
  ( cd "$B" && git init -q -b main && git add -A && git commit -qm init )
  printf '# t\n\nこの文書はスキーマを書く。`b.conf` も読む。日本語の文章である。\n' > "$B/docs/s.md"
}
hook_in() { # <cwd> <file>
  jq -c -n --arg f "$2" --arg cwd "$1" '{session_id:"s", cwd:$cwd, hook_event_name:"PostToolUse", tool_name:"Write", tool_input:{file_path:$f}, tool_response:{}}' | "$SCRIPT"
}

@test "hook mode: a document of another repository is checked against that repository's glossary and names" {
  repo_b
  run hook_in "$R" "$B/docs/s.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
  printf '# t\n\nこの文書はスキーマを書く。日本語の文章である。\n' > "$R/docs/s.md"   # the same word in a, without it
  run hook_in "$B" "$R/docs/s.md"
  ctx | grep -q "スキーマ"
}

@test "a document outside every repository is not checked, in hook mode and in CLI mode" {
  O="$BATS_TEST_TMPDIR/outside"; mkdir -p "$O"
  printf '# t\n\nこのフレームワークは `harness.yaml` を読む。日本語の文章である。\n' > "$O/x.md"
  run hook_in "$R" "$O/x.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
  printf '# t\n\n`Makefile` を読む。\n' > "$R/docs/clean.md"
  run cli "$O/x.md" "$R/docs/clean.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
}

@test ".textlintignore: docs/legacy/** leaves a document out; docs/legacy/ leaves nothing out" {
  mkdir -p "$R/docs/legacy/old"
  printf '# t\n\n設定は `harness.yaml` に置く。\n' > "$R/docs/legacy/a.md"
  printf '# t\n\n設定は `harness.yaml` に置く。\n' > "$R/docs/legacy/old/b.md"
  printf '# ignored\n\ndocs/legacy/**\n' > "$R/.textlintignore"
  run hook "$R/docs/legacy/a.md"; [ "$status" -eq 0 ]; [ -z "$output" ]
  run cli "$R/docs/legacy/a.md" docs/legacy/old/b.md; [ "$status" -eq 0 ]; [ -z "$output" ]
  printf 'docs/legacy/\n' > "$R/.textlintignore"
  run hook "$R/docs/legacy/a.md"; ctx | grep -q "harness.yaml"
  run cli "$R/docs/legacy/a.md"; [ "$status" -eq 1 ]
}

@test "CLI mode with documents of two repositories uses each one's glossary" {
  repo_b
  printf '# t\n\nこの文書はスキーマを書く。日本語の文章である。\n' > "$R/docs/s.md"
  run cli "$B/docs/s.md" "$R/docs/s.md"
  [ "$status" -eq 1 ]
  [ "$(printf '%s\n' "$output" | grep -c 'スキーマ')" -eq 1 ]
  [[ "$output" == *"docs/s.md"* ]] || false
  run cli "$B/docs/s.md"
  [ "$status" -eq 0 ]; [ -z "$output" ]
}

@test "hook mode in a confined environment runs git under the rules, and checks nothing without them" {
  CO="$BATS_TEST_TMPDIR/checkout"; mkdir -p "$CO/plugins"
  cp -R "$BATS_TEST_DIRNAME/../.." "$CO/plugins/uskn-harness"
  printf 'kind=confined\n' > "$CO/.uskn-environment"
  CSCRIPT="$CO/plugins/uskn-harness/hooks/scripts/terms-check.sh"
  SBLOG="$BATS_TEST_TMPDIR/sandbox-exec.log"; mkdir -p "$BATS_TEST_TMPDIR/sbx"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s"\nwhile [ $# -gt 0 ]; do case "$1" in -f | -D) shift 2 ;; *) break ;; esac; done\nexec "$@"\n' "$SBLOG" > "$BATS_TEST_TMPDIR/sbx/sandbox-exec"
  chmod +x "$BATS_TEST_TMPDIR/sbx/sandbox-exec"
  printf '# t\n\n設定は `harness.yaml` に置く。\n' > "$R/docs/ng.md"
  input="$(jq -c -n --arg f "$R/docs/ng.md" --arg cwd "$R" '{session_id:"s", cwd:$cwd, tool_name:"Write", tool_input:{file_path:$f}}')"
  run env USKN_HARNESS_OS=Darwin PATH="$BATS_TEST_TMPDIR/sbx:$PATH" "$CSCRIPT" <<<"$input"
  ctx | grep -q "harness.yaml"
  RR="$(cd "$R" && pwd -P)"
  grep -q "confined.sb -D ROOT=$RR/docs -D HOME=[^ ]* -D TMP=[^ ]* -D GITDIR=$RR/.git git -C $RR/docs rev-parse --show-toplevel" "$SBLOG"
  grep -q "confined.sb -D ROOT=$RR -D HOME=[^ ]* -D TMP=[^ ]* -D GITDIR=$RR/.git git -C $RR ls-files" "$SBLOG"
  run env USKN_HARNESS_OS=Linux "$CSCRIPT" <<<"$input"
  [ "$status" -eq 0 ]; [ -z "$output" ]
}
