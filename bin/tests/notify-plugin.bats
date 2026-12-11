#!/usr/bin/env bats
# Tests for the uskn-notify plugin and what sync and doctor do for it (spec: notify-plugin, harness-doctor).
# HOME, CLAUDE_CONFIG_DIR and the state dir point into $BATS_TEST_TMPDIR; network and install steps are stubbed.

REPO="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
CLI="$REPO/bin/uskn-harness"
PLUGIN="$REPO/plugins/uskn-notify"
# The real interpreter, resolved before setup moves HOME: a shim manager behind `python3` may not run under the test HOME.
PY3="$(python3 -c 'import sys; print(sys.executable)' 2>/dev/null)"
COMMANDS="claude-notify claude-notify.ps1 claude-notify-hook claude-notify-nag claude-notify-daemon claude-notify-ntfy-sub install-voicevox-engine claude-notify-kana install-kanalizer"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export CLAUDE_CONFIG_DIR="$HOME/.claude"
  export USKN_HARNESS_DIR="$REPO"
  export USKN_HARNESS_STUB_NET=1
  export USKN_HARNESS_STUB_LOG="$BATS_TEST_TMPDIR/net.log"
  export XDG_STATE_HOME="$HOME/.local/state"; unset USKN_STATE_DIR USKN_HARNESS_OS
  mkdir -p "$HOME/.local/bin" "$CLAUDE_CONFIG_DIR/skills"
  : > "$USKN_HARNESS_STUB_LOG"
  BIN="$HOME/.local/bin"
  AGENTS="$HOME/Library/LaunchAgents"
  RECORDS="$XDG_STATE_HOME/uskn-harness/notify-installed"
  export PATH="$HOME/.local/bin:$PATH"
  printf '#!/bin/sh\necho "9.9.9 (Claude Code)"\n' > "$BIN/claude"; chmod +x "$BIN/claude"
}

refute() { ! "$@"; }
sha() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | awk '{print $1}'; }
# agents_in_sourced_cli <os>: run ensure_notify_agents from the sourced script with run_step answering success,
# so the hash record is written without launchctl.
agents_in_sourced_cli() {
  run env USKN_HARNESS_OS="$1" bash -c "USKN_HARNESS_SOURCED=1 . '$CLI'; HARNESS='$REPO'; run_step() { shift; echo \"ran \$*\"; return 0; }; ensure_notify_agents"
}

# ------------------------------------------------------------------ the plugin itself

@test "the plugin carries its manifest, hooks.json and the nine commands" {
  [ "$(jq -r .name "$PLUGIN/.claude-plugin/plugin.json")" = uskn-notify ]
  for c in $COMMANDS; do [ -f "$PLUGIN/bin/$c" ] || { echo "missing $c"; false; }; done
}

@test "hooks.json calls claude-notify-hook from the plugin root on Notification, UserPromptSubmit and Stop" {
  run jq -r '.hooks | to_entries[] | "\(.key) \(.value[0].hooks[0].command)"' "$PLUGIN/hooks/hooks.json"
  [ "$status" -eq 0 ]
  [[ "$output" == *'Notification "${CLAUDE_PLUGIN_ROOT}"/bin/claude-notify-hook notification'* ]] || false
  [[ "$output" == *'UserPromptSubmit "${CLAUDE_PLUGIN_ROOT}"/bin/claude-notify-hook stop'* ]] || false
  [[ "$output" == *'Stop "${CLAUDE_PLUGIN_ROOT}"/bin/claude-notify-hook done'* ]] || false
}

@test "make verify shellchecks the plugin's bash commands and leaves out the Python and PowerShell ones" {
  run bash -c "cd '$REPO' && printf 'include Makefile\nprint-scripts: ; @echo \$(SCRIPTS)\n' | make -s -f - print-scripts"
  [ "$status" -eq 0 ]
  [[ "$output" == *"plugins/uskn-notify/bin/claude-notify-hook"* ]] || false
  refute grep -q 'claude-notify-daemon' <<<"$output"
  refute grep -q 'claude-notify.ps1' <<<"$output"
}

# ------------------------------------------------------------------ commands in ~/.local/bin

@test "sync links every command of the plugin into ~/.local/bin, the PowerShell speaker next to claude-notify" {
  run "$CLI" sync --no-pull
  [ "$status" -eq 0 ]
  for c in $COMMANDS; do [ "$(readlink "$BIN/$c")" = "../share/uskn-harness/plugins/uskn-notify/bin/$c" ] || { echo "not linked: $c"; false; }; done
  for c in $COMMANDS; do [ "$BIN/$c" -ef "$PLUGIN/bin/$c" ] || { echo "not resolved: $c"; false; }; done
  [[ "$output" == *"created"*"notify command claude-notify.ps1"* ]] || false
}

@test "a second sync reports the command links as ok" {
  "$CLI" sync --no-pull >/dev/null
  run "$CLI" sync --no-pull
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok        notify command claude-notify-hook"* ]] || false
}

@test "a real file where a command link goes is a conflict, left alone, and sync still exits 0" {
  echo 'old copy' > "$BIN/claude-notify"
  run "$CLI" sync --no-pull
  [ "$status" -eq 0 ]
  [[ "$output" == *"conflict"*"notify command claude-notify:"* ]] || false
  [ "$(cat "$BIN/claude-notify")" = 'old copy' ]
}

@test "sync neither creates nor changes ~/.config/claude-notify/config.env" {
  run "$CLI" sync --no-pull
  [ ! -e "$HOME/.config/claude-notify/config.env" ]
  mkdir -p "$HOME/.config/claude-notify"; echo 'CLAUDE_NOTIFY_TOKEN="secret"' > "$HOME/.config/claude-notify/config.env"
  before="$(cksum < "$HOME/.config/claude-notify/config.env")"
  run "$CLI" sync --no-pull
  [ "$(cksum < "$HOME/.config/claude-notify/config.env")" = "$before" ]
}

@test "sync --remove takes out the command links and nothing else in ~/.local/bin" {
  "$CLI" sync --no-pull >/dev/null
  echo mine > "$BIN/mine"
  run "$CLI" sync --remove
  [ "$status" -eq 0 ]
  for c in $COMMANDS; do [ ! -L "$BIN/$c" ] || { echo "still linked: $c"; false; }; done
  [ "$(cat "$BIN/mine")" = mine ]
  [ -x "$BIN/claude" ]
}

# ------------------------------------------------------------------ LaunchAgents (macOS)

@test "macOS: an existing LaunchAgent with no recorded hash is installed again through ~/.local/bin" {
  mkdir -p "$AGENTS"; touch "$AGENTS/com.claude.notify-daemon.plist"
  USKN_HARNESS_OS=Darwin run "$CLI" sync --no-pull
  [ "$status" -eq 0 ]
  grep -qF "$BIN/claude-notify-daemon install" "$USKN_HARNESS_STUB_LOG"
  refute grep -q 'claude-notify-ntfy-sub install' "$USKN_HARNESS_STUB_LOG"
}

@test "macOS: a successful install records the command's hash and is reported as updated" {
  mkdir -p "$AGENTS"; touch "$AGENTS/com.claude.notify-daemon.plist"
  agents_in_sourced_cli Darwin
  [ "$status" -eq 0 ]
  [[ "$output" == *"ran $BIN/claude-notify-daemon install"* ]] || false
  [[ "$output" == *"updated"*"LaunchAgent com.claude.notify-daemon"* ]] || false
  [ "$(cat "$RECORDS/com.claude.notify-daemon.sha256")" = "$(sha "$PLUGIN/bin/claude-notify-daemon")" ]
}

@test "macOS: an unchanged command is not installed again and is reported as ok" {
  mkdir -p "$AGENTS" "$RECORDS"; touch "$AGENTS/com.claude.notify-ntfy-sub.plist"
  sha "$PLUGIN/bin/claude-notify-ntfy-sub" > "$RECORDS/com.claude.notify-ntfy-sub.sha256"
  agents_in_sourced_cli Darwin
  [ "$status" -eq 0 ]
  refute grep -q 'ran ' <<<"$output"
  [[ "$output" == *"ok        LaunchAgent com.claude.notify-ntfy-sub"* ]] || false
}

@test "macOS: without a plist nothing is installed; sync never opts in on its own" {
  USKN_HARNESS_OS=Darwin run "$CLI" sync --no-pull
  [ "$status" -eq 0 ]
  refute grep -q ' install$' "$USKN_HARNESS_STUB_LOG"
  [ ! -e "$AGENTS" ]
}

@test "Linux: the LaunchAgent step does not run and does not show up" {
  mkdir -p "$AGENTS"; touch "$AGENTS/com.claude.notify-daemon.plist"
  USKN_HARNESS_OS=Linux run "$CLI" sync --no-pull
  [ "$status" -eq 0 ]
  refute grep -q 'LaunchAgent' <<<"$output"
  refute grep -q 'install$' "$USKN_HARNESS_STUB_LOG"
}

# ------------------------------------------------------------------ doctor

@test "doctor: linked commands are ok, a real file is a warn with its path" {
  "$CLI" sync --no-pull >/dev/null
  rm "$BIN/claude-notify-hook"; echo 'old copy' > "$BIN/claude-notify-hook"
  run "$CLI" doctor
  [[ "$output" == *"ok        notify command claude-notify"* ]] || false
  [[ "$output" == *"warn      notify command claude-notify-hook"*"$BIN/claude-notify-hook"* ]] || false
}

# ------------------------------------------------------------------ the confined environment (spec: notify-plugin)

load fixtures/confined

@test "confined sync puts no notify command into ~/.local/bin and removes the links into the harness" {
  CO="$BATS_TEST_TMPDIR/co"; confined_copy "$CO"; shared_tools "$BATS_TEST_TMPDIR/tools"; mark_confined "$CO" "$BATS_TEST_TMPDIR/tools"
  ln -s "$CO/plugins/uskn-notify/bin/claude-notify-hook" "$BIN/claude-notify-hook"
  echo mine > "$BIN/claude-notify-nag"
  USKN_HARNESS_DIR="$CO" run "$CLI" sync --no-pull
  [ "$status" -eq 0 ]
  [ ! -e "$BIN/claude-notify" ]; [ ! -L "$BIN/claude-notify" ]
  [ ! -L "$BIN/claude-notify-hook" ]
  [ "$(cat "$BIN/claude-notify-nag")" = mine ]
}

@test "confined sync on macOS runs no LaunchAgent step and does not mention it" {
  CO="$BATS_TEST_TMPDIR/co"; confined_copy "$CO"; shared_tools "$BATS_TEST_TMPDIR/tools"; mark_confined "$CO" "$BATS_TEST_TMPDIR/tools"
  mkdir -p "$AGENTS"; : > "$AGENTS/com.claude.notify-daemon.plist"
  USKN_HARNESS_DIR="$CO" USKN_HARNESS_OS=Darwin run "$CLI" sync --no-pull
  [ "$status" -eq 0 ]
  [[ "$output" != *"LaunchAgent"* ]] || false
  refute grep -q install "$USKN_HARNESS_STUB_LOG"
  [ ! -e "$RECORDS" ]
}

# ------------------------------------------------------------------ claude-notify speaking on macOS

# stub_speaker <dir>: put uname (Darwin), python3, curl (logs the audio_query text, answers VOICEVOX and writes a WAV for -o), afplay (logs, and holds
# its file for AFPLAY_HOLD seconds like a playback in flight) and say (logs) into <dir>.
stub_speaker() {
  mkdir -p "$1"
  printf '#!/bin/sh\necho Darwin\n' > "$1/uname"
  cat > "$1/curl" <<'STUB'
#!/bin/sh
out=""
last=""
while [ $# -gt 0 ]; do [ "$1" = -o ] && { out="$2"; shift; }; last="$1"; shift; done
last="${last#*text=}"; last="${last%%&*}"
if [ -n "$out" ]; then printf 'RIFFfakeWAVE' > "$out"; else echo "query $last" >> "$SPEAK_LOG"; echo '{}'; fi
STUB
  printf '#!/bin/sh\necho "afplay $1" >> "$SPEAK_LOG"\nsleep "${AFPLAY_HOLD:-0}"\n' > "$1/afplay"
  printf '#!/bin/sh\necho "say $*" >> "$SPEAK_LOG"\n' > "$1/say"
  # python3 -c only URL-encodes the text: the stub passes it through unencoded so the log shows what VOICEVOX was given.
  # Anything else (claude-notify-kana) goes to the real interpreter; a shim manager may not run under the test's HOME.
  printf '#!/bin/sh\nif [ "$1" = -c ]; then printf "%%s\\n" "$3"; else exec "%s" "$@"; fi\n' "$PY3" > "$1/python3"
  chmod +x "$1"/*
}

@test "claude-notify on macOS: two notifications that overlap both play through VOICEVOX, neither falls back to say" {
  stub_speaker "$BATS_TEST_TMPDIR/stubs"
  export SPEAK_LOG="$BATS_TEST_TMPDIR/speak.log" TMPDIR="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$TMPDIR"
  PATH="$BATS_TEST_TMPDIR/stubs:$PATH" AFPLAY_HOLD=2 "$PLUGIN/bin/claude-notify" first &
  sleep 1
  PATH="$BATS_TEST_TMPDIR/stubs:$PATH" "$PLUGIN/bin/claude-notify" second
  wait
  cat "$SPEAK_LOG"
  refute grep -q '^say' "$SPEAK_LOG"
  [ "$(grep -c '^afplay' "$SPEAK_LOG")" -eq 2 ]
}

@test "claude-notify on macOS: the WAV goes under TMPDIR and is removed after playback" {
  stub_speaker "$BATS_TEST_TMPDIR/stubs"
  export SPEAK_LOG="$BATS_TEST_TMPDIR/speak.log" TMPDIR="$BATS_TEST_TMPDIR/tmp/"; mkdir -p "$TMPDIR"
  PATH="$BATS_TEST_TMPDIR/stubs:$PATH" run "$PLUGIN/bin/claude-notify" hello
  [ "$status" -eq 0 ]
  grep -qE "^afplay $BATS_TEST_TMPDIR/tmp/voicevox_" "$SPEAK_LOG"
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/tmp")" ]
}

# ------------------------------------------------------------------ claude-notify-kana (spec: notify-kana)

KANA="$PLUGIN/bin/claude-notify-kana"

# kana <text>: run the converter with the dictionary at $BATS_TEST_TMPDIR/dict.tsv and no kanalizer on the path.
kana() { CLAUDE_NOTIFY_KANA_DICT="$BATS_TEST_TMPDIR/dict.tsv" run "$PY3" -S "$KANA" "$1"; }
dict() { printf '%s\n' "$@" > "$BATS_TEST_TMPDIR/dict.tsv"; }

@test "kana: a word in the dictionary becomes its reading" {
  dict $'GitHub\tギットハブ'
  kana 'GitHubで完了しました'
  [ "$status" -eq 0 ]
  [ "$output" = 'ギットハブで完了しました' ]
}

@test "kana: the dictionary matches without regard to case, after the exact spelling" {
  dict $'claude\tクロード' $'PR\tプルリク'
  kana 'ClaudeがPRを作りました'
  [ "$output" = 'クロードがプルリクを作りました' ]
}

@test "kana: a hyphenated word is looked up whole, then part by part" {
  dict $'uskn-harness\tユースケンハーネス' $'notify\tノティファイ'
  kana 'uskn-harnessとclaude-notify'
  [ "$output" = 'ユースケンハーネスとclaudeノティファイ' ]
}

@test "kana: comment lines, blank lines and malformed lines in the dictionary are skipped" {
  dict '# comment' '' 'no-tab-here' $'Mac\tマック'
  kana 'Macです'
  [ "$status" -eq 0 ]
  [ "$output" = 'マックです' ]
}

@test "kana: without a dictionary file the other rules still apply and the exit code is 0" {
  kana 'PRを作りました'
  [ "$status" -eq 0 ]
  [ "$output" = 'ピーアールを作りました' ]
}

@test "kana: CLAUDE_NOTIFY_KANA_DICT unset reads ~/.config/claude-notify/kana-dict.tsv" {
  mkdir -p "$HOME/.config/claude-notify"; printf 'Mac\tマック\n' > "$HOME/.config/claude-notify/kana-dict.tsv"
  run "$PY3" -S "$KANA" 'Macです'
  [ "$output" = 'マックです' ]
}

@test "kana: an upper-case word of 2 to 6 letters is spelled out letter by letter" {
  kana 'APIとCIとPRとXYZABC'
  [ "$output" = 'エーピーアイとシーアイとピーアールとエックスワイゼットエービーシー' ]
}

@test "kana: an upper-case word of 7 letters or one letter is not spelled out" {
  kana 'ABCDEFGとA'
  [ "$output" = 'ABCDEFGとA' ]
}

@test "kana: without kanalizer a word no rule settles stays in letters" {
  kana 'Kubernetesを入れました'
  [ "$status" -eq 0 ]
  [ "$output" = 'Kubernetesを入れました' ]
}

@test "kana: Japanese, digits, symbols and spaces are left as they are" {
  kana '3件の確認待ちです。 100% (済) '
  [ "$output" = '3件の確認待ちです。 100% (済) ' ]
}

@test "kana: the message can come on standard input" {
  dict $'Mac\tマック'
  CLAUDE_NOTIFY_KANA_DICT="$BATS_TEST_TMPDIR/dict.tsv" run "$PY3" -S "$KANA" <<<'Macです'
  [ "$output" = 'マックです' ]
}

# fake_kanalizer: a module named kanalizer whose convert() marks what it was given, on PYTHONPATH.
fake_kanalizer() {
  mkdir -p "$BATS_TEST_TMPDIR/py"
  printf 'def convert(word):\n    return "<" + word + ">"\n' > "$BATS_TEST_TMPDIR/py/kanalizer.py"
}

@test "kana: with kanalizer a word no other rule settles gets its estimate, given in lower case" {
  fake_kanalizer
  CLAUDE_NOTIFY_KANA_DICT="$BATS_TEST_TMPDIR/dict.tsv" PYTHONPATH="$BATS_TEST_TMPDIR/py" run "$PY3" "$KANA" 'Kubernetesを入れました'
  [ "$output" = '<kubernetes>を入れました' ]
}

@test "kana: with kanalizer a camelCase word and a word with digits are estimated part by part" {
  fake_kanalizer
  CLAUDE_NOTIFY_KANA_DICT="$BATS_TEST_TMPDIR/dict.tsv" PYTHONPATH="$BATS_TEST_TMPDIR/py" run "$PY3" "$KANA" 'useStateとvite5'
  [ "$output" = '<use><state>と<vite>5' ]
}

@test "kana: the dictionary and the acronym rule win over kanalizer" {
  fake_kanalizer; dict $'GitHub\tギットハブ'
  CLAUDE_NOTIFY_KANA_DICT="$BATS_TEST_TMPDIR/dict.tsv" PYTHONPATH="$BATS_TEST_TMPDIR/py" run "$PY3" "$KANA" 'GitHubのAPI'
  [ "$output" = 'ギットハブのエーピーアイ' ]
}

@test "kana: a kanalizer error leaves that word in letters" {
  mkdir -p "$BATS_TEST_TMPDIR/py"; printf 'def convert(word):\n    raise ValueError(word)\n' > "$BATS_TEST_TMPDIR/py/kanalizer.py"
  CLAUDE_NOTIFY_KANA_DICT="$BATS_TEST_TMPDIR/dict.tsv" PYTHONPATH="$BATS_TEST_TMPDIR/py" run "$PY3" "$KANA" 'Kubernetesです'
  [ "$status" -eq 0 ]
  [ "$output" = 'Kubernetesです' ]
}

# ------------------------------------------------------------------ claude-notify converts before speaking (spec: notify-kana)

@test "claude-notify on macOS: the text VOICEVOX gets has gone through the dictionary" {
  stub_speaker "$BATS_TEST_TMPDIR/stubs"
  export SPEAK_LOG="$BATS_TEST_TMPDIR/speak.log" TMPDIR="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$TMPDIR"
  mkdir -p "$HOME/.config/claude-notify"; printf 'uskn-harness\tユースケンハーネス\n' > "$HOME/.config/claude-notify/kana-dict.tsv"
  PATH="$BATS_TEST_TMPDIR/stubs:$PATH" run "$PLUGIN/bin/claude-notify" 'uskn-harness、PRを作りました'
  [ "$status" -eq 0 ]
  grep -qxF 'query ユースケンハーネス、ピーアールを作りました' "$SPEAK_LOG"
}

@test "claude-notify on macOS: when the conversion fails the message is spoken as it was" {
  stub_speaker "$BATS_TEST_TMPDIR/stubs"
  export SPEAK_LOG="$BATS_TEST_TMPDIR/speak.log" TMPDIR="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$TMPDIR"
  printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/broken-python"; chmod +x "$BATS_TEST_TMPDIR/broken-python"
  PATH="$BATS_TEST_TMPDIR/stubs:$PATH" CLAUDE_NOTIFY_KANA_PYTHON="$BATS_TEST_TMPDIR/broken-python" run "$PLUGIN/bin/claude-notify" 'PRを作りました'
  [ "$status" -eq 0 ]
  grep -qxF 'query PRを作りました' "$SPEAK_LOG"
}

@test "claude-notify on macOS: an empty conversion is a failure too" {
  stub_speaker "$BATS_TEST_TMPDIR/stubs"
  export SPEAK_LOG="$BATS_TEST_TMPDIR/speak.log" TMPDIR="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$TMPDIR"
  printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/silent-python"; chmod +x "$BATS_TEST_TMPDIR/silent-python"
  PATH="$BATS_TEST_TMPDIR/stubs:$PATH" CLAUDE_NOTIFY_KANA_PYTHON="$BATS_TEST_TMPDIR/silent-python" run "$PLUGIN/bin/claude-notify" 'PRを作りました'
  grep -qxF 'query PRを作りました' "$SPEAK_LOG"
}

@test "claude-notify: the kanalizer venv's Python runs the conversion when it is there" {
  stub_speaker "$BATS_TEST_TMPDIR/stubs"
  export SPEAK_LOG="$BATS_TEST_TMPDIR/speak.log" TMPDIR="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$TMPDIR"
  venv="$HOME/.local/share/claude-notify/venv/bin"; mkdir -p "$venv"
  printf '#!/bin/sh\necho "venv $*" >> "$SPEAK_LOG"\nexec "%s" "$@"\n' "$PY3" > "$venv/python3"; chmod +x "$venv/python3"
  PATH="$BATS_TEST_TMPDIR/stubs:$PATH" run "$PLUGIN/bin/claude-notify" 'PRです'
  grep -q "^venv $PLUGIN/bin/claude-notify-kana" "$SPEAK_LOG"
  grep -qxF 'query ピーアールです' "$SPEAK_LOG"
}

# ------------------------------------------------------------------ install-kanalizer (spec: notify-plugin, notify-kana)

# fake_python <log>: a python3 whose `-m venv <dir>` makes <dir>/bin/python3, a copy of itself that logs every call.
fake_python() {
  cat > "$BATS_TEST_TMPDIR/fake-python3" <<STUB
#!/bin/sh
echo "\$0 \$*" >> "$1"
if [ "\$1" = -m ] && [ "\$2" = venv ]; then mkdir -p "\$3/bin"; cp "\$0" "\$3/bin/python3"; fi
exit 0
STUB
  chmod +x "$BATS_TEST_TMPDIR/fake-python3"
}

@test "install-kanalizer makes the venv under ~/.local/share/claude-notify and installs the pinned kanalizer there" {
  log="$BATS_TEST_TMPDIR/py.log"; fake_python "$log"
  PYTHON="$BATS_TEST_TMPDIR/fake-python3" run "$PLUGIN/bin/install-kanalizer"
  [ "$status" -eq 0 ]
  venv="$HOME/.local/share/claude-notify/venv"
  grep -qF -- "-m venv $venv" "$log"
  grep -qF -- "$venv/bin/python3 -m pip install --quiet --disable-pip-version-check kanalizer==$(jq -r .clis.kanalizer.version "$REPO/deps.json")" "$log"
}

@test "install-kanalizer pins the version deps.json records" {
  [ "$(jq -r .clis.kanalizer.version "$REPO/deps.json")" = 0.1.1 ]
  grep -q 'KANALIZER_VERSION:-0.1.1}' "$PLUGIN/bin/install-kanalizer"
}

@test "install-kanalizer uninstall removes the venv and nothing else" {
  venv="$HOME/.local/share/claude-notify/venv"; mkdir -p "$venv/bin"; echo keep > "$HOME/.local/share/claude-notify/other"
  run "$PLUGIN/bin/install-kanalizer" uninstall
  [ "$status" -eq 0 ]
  [ ! -e "$venv" ]
  [ "$(cat "$HOME/.local/share/claude-notify/other")" = keep ]
}

@test "sync never installs kanalizer: no venv appears" {
  run "$CLI" sync --no-pull
  [ ! -e "$HOME/.local/share/claude-notify/venv" ]
  refute grep -q install-kanalizer "$USKN_HARNESS_STUB_LOG"
}
