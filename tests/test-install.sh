#!/bin/sh
# INV-11 and `uskn-harness install`: what it puts in the user layer, and how it treats files already there.
# Every case runs on an empty HOME and on a version list of its own, so nothing is fetched from the network.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

H="$ROOT/bin/uskn-harness"

platform() {
  _os=$(uname -s | tr '[:upper:]' '[:lower:]')
  _arch=$(uname -m)
  case $_arch in arm64) _arch=aarch64 ;; esac
  echo "$_os-$_arch"
}

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# skill_repo DIR: a git repository holding skills/probe/SKILL.md; prints its commit.
skill_repo() {
  git init -q "$1"
  git -C "$1" config user.email test@example.invalid
  git -C "$1" config user.name test
  git -C "$1" config commit.gpgsign false
  mkdir -p "$1/skills/probe"
  printf '%s\n' '---' 'name: probe' 'description: A probe skill.' '---' 'Probe.' >"$1/skills/probe/SKILL.md"
  git -C "$1" add -A
  git -C "$1" commit -q -m probe
  git -C "$1" rev-parse HEAD
}

# tool_archive DIR VERSION: a tarball DIR/faketool.tar.gz holding faketool-VERSION/faketool, which prints VERSION.
tool_archive() {
  mkdir -p "$1/src/faketool-$2"
  printf '#!/bin/sh\necho %s\n' "$2" >"$1/src/faketool-$2/faketool"
  chmod +x "$1/src/faketool-$2/faketool"
  (cd "$1/src" && tar -czf ../faketool.tar.gz "faketool-$2")
}

# env: a HOME and an empty version list, in $W (home: $W/home, list: $W/versions.txt).
setup_env() {
  W=$(scratch)
  mkdir -p "$W/home"
  : >"$W/versions.txt"
}

install() {
  HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" sh "$H" install "$@"
}

C() { echo "$W/home/.claude/$1"; }

dry_run_writes_nothing() {
  setup_env
  install --dry-run >"$W/out"
  grep -q '^+++ ' "$W/out"
  grep -q 'settings.json' "$W/out"
  test -z "$(find "$W/home" -mindepth 1 | head -n 1)"
}

diff_before_write() {
  setup_env
  install >"$W/out"
  d=$(grep -n '^+++ .*settings.json' "$W/out" | head -n 1 | cut -d: -f1)
  w=$(grep -n '^installed: settings.json' "$W/out" | head -n 1 | cut -d: -f1)
  test -n "$d"
  test -n "$w"
  test "$d" -lt "$w"
  cmp "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
}

conflict_left_alone() {
  setup_env
  mkdir -p "$W/home/.claude"
  echo '{"mine": true}' >"$(C settings.json)"
  fails install >"$W/out"
  grep -q '^conflict: settings.json' "$W/out"
  test "$(cat "$(C settings.json)")" = '{"mine": true}'
  # The rest is still placed.
  cmp "$(C CLAUDE.md)" "$ROOT/templates/user/instructions.md"
}

adopt_backs_up() {
  setup_env
  mkdir -p "$W/home/.claude"
  echo '{"mine": true}' >"$(C settings.json)"
  install --adopt >"$W/out"
  backup=$(sed -n 's/^backed up: settings.json -> //p' "$W/out")
  test -n "$backup"
  test "$(cat "$backup")" = '{"mine": true}'
  cmp "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
  # Adopted, the file is managed: a later install neither conflicts nor backs it up again.
  install >"$W/out2"
  fails grep -q -e '^conflict' -e '^backed up' "$W/out2"
}

second_run_changes_nothing() {
  setup_env
  r=$(scratch)
  sha=$(skill_repo "$r")
  echo "skill probe $sha - 2026-12-11 - file://$r#skills/probe" >"$W/versions.txt"
  install >/dev/null
  before=$(cd "$W/home" && find . -type f | sort | while read -r f; do printf '%s %s\n' "$f" "$(sha256 "$f")"; done)
  install >"$W/out"
  after=$(cd "$W/home" && find . -type f | sort | while read -r f; do printf '%s %s\n' "$f" "$(sha256 "$f")"; done)
  test "$before" = "$after"
  fails grep -q -e '^+++ ' -e '^installed' "$W/out"
}

places_everything() {
  setup_env
  r=$(scratch)
  sha=$(skill_repo "$r")
  echo "skill probe $sha - 2026-12-11 - file://$r#skills/probe" >"$W/versions.txt"
  install >/dev/null
  cmp "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
  cmp "$(C uskn-harness/untrusted/settings.json)" "$ROOT/tiers/untrusted/settings.json"
  cmp "$(C CLAUDE.md)" "$ROOT/templates/user/instructions.md"
  cmp "$(C skills/probe/SKILL.md)" "$r/skills/probe/SKILL.md"
}

only_listed_versions() {
  setup_env
  a=$(scratch)
  tool_archive "$a" 1.0
  sum=$(sha256 "$a/faketool.tar.gz")
  # A download whose checksum differs from the list is refused, and nothing is installed.
  echo "user-tool faketool 1.0 $(awk 'BEGIN { for (i = 0; i < 64; i++) printf "0" }') 2026-12-11 $(platform) file://$a/faketool.tar.gz" >"$W/versions.txt"
  fails install >"$W/out" 2>&1
  test ! -e "$(C uskn-harness/tools/bin/faketool)"
  # The listed version, with its checksum, is installed.
  echo "user-tool faketool 1.0 $sum 2026-12-11 $(platform) file://$a/faketool.tar.gz" >"$W/versions.txt"
  install >"$W/out" 2>&1
  test "$("$(C uskn-harness/tools/bin/faketool)")" = 1.0
  # A tool for `make setup` only does not reach the user layer.
  setup_env
  echo "tool faketool 1.0 $sum 2026-12-11 $(platform) file://$a/faketool.tar.gz" >"$W/versions.txt"
  install >/dev/null 2>&1
  test ! -e "$(C uskn-harness/tools/bin/faketool)"
}

instructions_size_checked() {
  sh "$ROOT/scripts/check-instructions.sh" "$ROOT/templates/user/instructions.md"
  d=$(scratch)
  awk 'BEGIN { for (i = 0; i < 2000; i++) printf "a" }' >"$d/ok.md"
  sh "$ROOT/scripts/check-instructions.sh" "$d/ok.md"
  awk 'BEGIN { for (i = 0; i < 2001; i++) printf "a" }' >"$d/big.md"
  fails sh "$ROOT/scripts/check-instructions.sh" "$d/big.md"
}

it "INV-11：install --dry-run は、書く予定の差分を出力し、ファイルを1つも変えない" dry_run_writes_nothing
it "INV-11：install は、書く前に差分を出力する" diff_before_write
it "INV-11：install は、管理の印が無い既存のファイルを変えず、衝突として知らせる" conflict_left_alone
it "INV-11：install --adopt は、衝突したファイルを退避してから書き、退避先を出力する" adopt_backs_up
it "install を2回続けて実行すると、2回目は何も変えない" second_run_changes_nothing
it "install は、dev の設定、untrusted の設定、共通の指示、版の一覧にある外部のスキルを置く" places_everything
it "install は、版の一覧と違う版の道具を入れない" only_listed_versions
it "共通の指示のひな形が2,000バイトを超えるとき、検査が失敗する" instructions_size_checked
finish
