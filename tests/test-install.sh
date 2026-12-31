#!/bin/sh
# INV-11 and `uskn-harness install`: what it puts in the user layer, and how it treats files already there.
# Every case runs on an empty HOME and on a version list of its own, so nothing is fetched from the network.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
# shellcheck source=tests/json-lib.sh
. "$(dirname "$0")/json-lib.sh"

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

# A person's install: at a terminal they answer the question; here --yes answers it.
install() {
  HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" sh "$H" install --yes "$@"
}

# The whole user layer, as paths with checksums.
layer_state() {
  (cd "$W/home" && find . \( -type f -o -type l \) | sort | while read -r f; do printf '%s %s\n' "$f" "$(cksum <"$f")"; done)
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

# A pull request or merge request with nothing left for the owner to settle opens ready for review.
instructions_ready_rule() {
  line=$(grep 'ready for review' "$ROOT/templates/user/instructions.md")
  case $line in
    *'make verify'*passes*draft*) ;;
    *) echo "no rule for when a pull request opens ready: $line"; return 1 ;;
  esac
}


# A change to code gets one review by a reviewer without the history before its pull request opens.
instructions_review_rule() {
  line=$(grep '/code-review' "$ROOT/templates/user/instructions.md")
  case $line in
    *'/code-review medium'*) ;;
    *) echo "no review before a pull request: $line"; return 1 ;;
  esac
}

# What the owner receives was run where it will be used, or says that it was not.
instructions_hand_over_rule() {
  line=$(grep 'hand over' "$ROOT/templates/user/instructions.md")
  case $line in
    *command*screen*integration*) ;;
    *) echo "no rule for what is handed over: $line"; return 1 ;;
  esac
  grep -q 'say it is untested' "$ROOT/templates/user/instructions.md"
}

# What Claude Code does to the user settings when a plugin is installed: its own keys are added, and the keys move.
plugin_rewrites_settings() {
  {
    echo '{'
    echo '  "enabledPlugins": { "uskn-harness@uskn-harness": true },'
    echo '  "extraKnownMarketplaces": { "uskn-harness": { "source": { "source": "github", "repo": "o/r" } } },'
    sed -e '1d' "$ROOT/tiers/dev/settings.json"
  } >"$(C settings.json)"
}

plugin_keys_survive() {
  setup_env
  install >/dev/null
  plugin_rewrites_settings
  before=$(layer_state)
  install >"$W/out"
  fails grep -q -e '^conflict' -e '^installed' -e '^+++ ' "$W/out"
  test "$(layer_state)" = "$before"
  grep -q enabledPlugins "$(C settings.json)"
}

# What a person adds inside the keys the harness places: more rules, and settings of their own.
person_adds_settings() {
  sed -e 's/"deny": \[/"defaultMode": "auto", "deny": [ "Bash(mine *)",/' \
    -e 's/"enabled": true,/"enabled": true, "excludedCommands": [ "git" ],/' "$1" >"$W/new"
  cp "$W/new" "$1"
}

person_additions_kept() {
  setup_env
  install >/dev/null
  person_adds_settings "$(C settings.json)"
  grep -q 'Bash(mine \*)' "$(C settings.json)"
  grep -q excludedCommands "$(C settings.json)"
  before=$(layer_state)
  install >"$W/out"
  fails grep -q -e '^conflict' -e '^installed' -e '^+++ ' "$W/out"
  test "$(layer_state)" = "$before"
}

changed_managed_file_is_conflict() {
  setup_env
  install >/dev/null
  # Someone, or some program, changes what install wrote: here a deny rule is gone and a plugin is enabled.
  plugin_rewrites_settings
  grep -v 'uskn-harness init' "$(C settings.json)" >"$W/new"
  cp "$W/new" "$(C settings.json)"
  echo '# mine' >>"$(C CLAUDE.md)"
  before=$(layer_state)
  fails install >"$W/out"
  grep -q '^conflict: settings.json' "$W/out"
  grep -q '^conflict: CLAUDE.md' "$W/out"
  test "$(layer_state)" = "$before"
  # --adopt backs both up before it overwrites them.
  install --adopt >"$W/out"
  backup=$(sed -n 's/^backed up: settings.json -> //p' "$W/out")
  grep -q enabledPlugins "$backup"
  grep -q '^backed up: CLAUDE.md' "$W/out"
  cmp "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
}

link_target_untouched() {
  setup_env
  mkdir -p "$W/home/.claude" "$W/elsewhere"
  echo '{"mine": true}' >"$W/elsewhere/settings.json"
  ln -s "$W/elsewhere/settings.json" "$(C settings.json)"
  fails install --adopt >"$W/out"
  grep -q '^conflict: settings.json' "$W/out"
  test "$(cat "$W/elsewhere/settings.json")" = '{"mine": true}'
  test -L "$(C settings.json)"
}

linked_folder_untouched() {
  setup_env
  r=$(scratch)
  sha=$(skill_repo "$r")
  echo "skill probe $sha - 2026-12-11 - file://$r#skills/probe" >"$W/versions.txt"
  mkdir -p "$W/home/.claude/skills" "$W/elsewhere/probe"
  ln -s "$W/elsewhere/probe" "$(C skills/probe)"
  fails install >"$W/out"
  grep -q '^conflict: skills/probe/SKILL.md' "$W/out"
  test -z "$(find "$W/elsewhere" -type f | head -n 1)"
  fails install --adopt >"$W/out"
  test -z "$(find "$W/elsewhere" -type f | head -n 1)"
}

dropped_skill_removed() {
  setup_env
  r=$(scratch)
  sha=$(skill_repo "$r")
  echo "skill probe $sha - 2026-12-11 - file://$r#skills/probe" >"$W/versions.txt"
  install >/dev/null
  test -f "$(C skills/probe/SKILL.md)"
  : >"$W/versions.txt"
  # The removal is shown first, and --dry-run removes nothing.
  install --dry-run >"$W/out"
  grep -q '^will remove: skills/probe/SKILL.md' "$W/out"
  test -f "$(C skills/probe/SKILL.md)"
  install >"$W/out"
  l=$(grep -n '^will remove: skills/probe/SKILL.md' "$W/out" | cut -d: -f1)
  w=$(grep -n '^removed: skills/probe/SKILL.md' "$W/out" | cut -d: -f1)
  test "$l" -lt "$w"
  test ! -e "$(C skills/probe)"
  fails grep -q 'skills/probe' "$(C uskn-harness/managed)"
  # A file the person changed is left, and named.
  echo "skill probe $sha - 2026-12-11 - file://$r#skills/probe" >"$W/versions.txt"
  install >/dev/null
  echo '# mine' >>"$(C skills/probe/SKILL.md)"
  : >"$W/versions.txt"
  fails install >"$W/out"
  grep -q '^conflict: skills/probe/SKILL.md' "$W/out"
  test -f "$(C skills/probe/SKILL.md)"
}

needs_a_person() {
  setup_env
  # Away from a terminal and without --yes, the changes are shown and nothing is written.
  fails env HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" sh "$H" install </dev/null >"$W/out" 2>&1
  grep -q '^+++ .*settings.json' "$W/out"
  test -z "$(find "$W/home" -mindepth 1 | head -n 1)"
  # With nothing to write, there is nothing to agree to.
  install >/dev/null
  HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" sh "$H" install </dev/null >"$W/out" 2>&1
}

# host_env: setup_env, a folder of host settings $W/hosts holding the host `mac`, and $W/bin first on PATH.
host_env() {
  setup_env
  mkdir -p "$W/hosts/mac" "$W/bin"
  cat >"$W/hosts/mac/settings.json" <<'EOF'
{
  "permissions": { "defaultMode": "auto", "deny": ["Bash(mac-only *)"] },
  "sandbox": { "excludedCommands": ["docker"] },
  "hooks": { "PreToolUse": [{ "matcher": "Bash", "hooks": [{ "type": "command", "command": "/opt/guard.sh" }] }] }
}
EOF
}

# hinstall ARGS...: install with the hosts folder of host_env.
hinstall() {
  HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" USKN_HARNESS_HOSTS="$W/hosts" PATH="$W/bin:$PATH" \
    sh "$H" install --yes "$@"
}

# has_all FILE: FILE holds every value of the dev settings and every value of the host `mac`.
has_all() {
  json_paths "$1" | LC_ALL=C sort -u >"$W/have"
  for s in "$ROOT/tiers/dev/settings.json" "$W/hosts/mac/settings.json"; do
    json_paths "$s" | LC_ALL=C sort -u >"$W/want"
    test -z "$(LC_ALL=C comm -23 "$W/want" "$W/have")"
  done
}

host_settings_layered() {
  host_env
  hinstall --host mac >"$W/out"
  grep -q '^+++ b/settings.json' "$W/out"
  grep -q 'mac-only' "$W/out"
  has_all "$(C settings.json)"
  # The untrusted tier stays as committed.
  cmp "$(C uskn-harness/untrusted/settings.json)" "$ROOT/tiers/untrusted/settings.json"
}

# as_host NAME: `hostname` on $W/bin answers NAME.
as_host() {
  printf '#!/bin/sh\necho %s\n' "$1" >"$W/bin/hostname"
  chmod +x "$W/bin/hostname"
}

host_flag_wins() {
  host_env
  mkdir -p "$W/hosts/other"
  echo '{ "permissions": { "deny": ["Bash(other-only *)"] } }' >"$W/hosts/other/settings.json"
  as_host other
  hinstall --host mac >/dev/null
  has_all "$(C settings.json)"
  fails grep -q 'other-only' "$(C settings.json)"
  # Nothing is remembered: the next run without --host follows the host name.
  hinstall >/dev/null
  grep -q 'other-only' "$(C settings.json)"
}

no_host_flag() {
  host_env
  as_host mac
  hinstall --no-host >"$W/out"
  cmp "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
  fails grep -q 'mac-only' "$W/out"
  fails hinstall --no-host --host mac >/dev/null 2>&1
}

host_from_hostname() {
  host_env
  as_host mac
  hinstall >/dev/null
  has_all "$(C settings.json)"
  # A host without a folder of its own gets the common settings alone.
  host_env
  as_host elsewhere
  hinstall >/dev/null
  cmp "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
}

unknown_host_fails() {
  host_env
  fails hinstall --host nowhere >"$W/out" 2>&1
  grep -q nowhere "$W/out"
  test -z "$(find "$W/home" -mindepth 1 | head -n 1)"
}

# A machine that has settings of its own in hosts/ of this repository runs the tests as any other machine does: a
# test file started there, whose case names no host, gets the common settings alone (tests/lib.sh).
machine_host_stays_out() {
  setup_env
  mkdir -p "$W/bin" "$W/tests"
  name=$(basename "$(find "$ROOT/hosts" -mindepth 1 -maxdepth 1 -type d | LC_ALL=C sort | head -n 1)")
  test -n "$name"
  as_host "$name"
  cat >"$W/tests/test-on-host.sh" <<EOF
. "$ROOT/tests/lib.sh"
plain_install() {
  HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" sh "$H" install --yes >/dev/null
}
it "install" plain_install
finish
EOF
  PATH="$W/bin:$PATH" sh "$W/tests/test-on-host.sh" >"$W/out"
  cmp "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
}

# bad_host NAME JSON: a host NAME whose settings are JSON.
bad_host() {
  mkdir -p "$W/hosts/$1"
  printf '%s\n' "$2" >"$W/hosts/$1/settings.json"
}

host_may_override() {
  host_env
  bad_host loose '{ "sandbox": { "failIfUnavailable": false } }'
  hinstall --host loose >/dev/null
  json_has "$(C settings.json)" sandbox.failIfUnavailable false
  fails json_has "$(C settings.json)" sandbox.failIfUnavailable true
}

host_may_grant_writes() {
  host_env
  bad_host w '{ "sandbox": { "filesystem": { "allowWrite": ["~/.cache"] } }, "permissions": { "additionalDirectories": ["/srv/shared"] } }'
  hinstall --host w >/dev/null
  # shellcheck disable=SC2088 # a settings value, meant literally
  json_has "$(C settings.json)" 'sandbox.filesystem.allowWrite[]' '~/.cache'
  json_has "$(C settings.json)" 'permissions.additionalDirectories[]' /srv/shared
}

host_keeps_denies() {
  host_env
  bad_host d '{ "permissions": { "deny": [], "allow": ["Bash(*uskn-harness install*)"] } }'
  hinstall --host d >/dev/null
  json_values "$ROOT/tiers/dev/settings.json" 'permissions.deny[]' | while IFS= read -r rule; do
    json_has "$(C settings.json)" 'permissions.deny[]' "$rule"
  done
}

host_without_node() {
  host_env
  USKN_HARNESS_NODE="$W/no-node" hinstall --host mac >"$W/out" 2>&1 && return 1
  grep -q 'node' "$W/out"
  cmp "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
  # Once node is there, the next run layers the host's settings over what the first one placed.
  hinstall --host mac >/dev/null
  has_all "$(C settings.json)"
}

host_doctor() {
  host_env
  as_host mac
  hinstall >/dev/null
  grep -v 'mac-only' "$(C settings.json)" >"$W/new"
  cp "$W/new" "$(C settings.json)"
  r=$(scratch)
  (cd "$r" && HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" USKN_HARNESS_HOSTS="$W/hosts" \
    PATH="$W/bin:$PATH" sh "$H" doctor) >"$W/out" 2>&1 || true
  grep -q 'user layer: ~/.claude/settings.json' "$W/out"
}

# private_env: host_env, and the private settings of this machine in $P. Neither the file nor its folder can be
# written by the person running the test, as when an administrator placed them.
private_env() {
  host_env
  mkdir "$W/private"
  P=$W/private/settings.json
  set_private '{
  "permissions": { "allow": ["Bash(private-only *)"], "deny": ["Bash(private-deny *)"] },
  "autoMode": { "allow": ["Merging in the repository hidden-name is approved"] }
}'
}

# set_private JSON: the private settings are JSON. Their folder can be written again once the case ends, so that
# whoever clears $TMPDIR can remove it.
set_private() {
  _locked="${_locked:-}
$W/private"
  trap unlock EXIT
  chmod u+w "$W/private"
  rm -f "$P"
  printf '%s\n' "$1" >"$P"
  chmod a-w "$P" "$W/private"
}

unlock() {
  printf '%s\n' "$_locked" | while IFS= read -r _d; do
    [ -z "$_d" ] || chmod -R u+w "$_d" 2>/dev/null || :
  done
}

# pinstall ARGS...: install with the hosts folder and the private settings of private_env.
pinstall() {
  HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" USKN_HARNESS_HOSTS="$W/hosts" \
    USKN_HARNESS_PRIVATE="$P" PATH="$W/bin:$PATH" sh "$H" install --yes "$@"
}

# pdoctor: doctor on the machine of private_env, from an empty folder; its output is in $W/out.
pdoctor() {
  _r=$(scratch)
  (cd "$_r" && HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" USKN_HARNESS_HOSTS="$W/hosts" \
    USKN_HARNESS_PRIVATE="$P" PATH="$W/bin:$PATH" sh "$H" doctor) >"$W/out" 2>&1 || true
}

# holds FILE SOURCE: FILE holds every value of the settings SOURCE.
holds() {
  json_paths "$1" | LC_ALL=C sort -u >"$W/have"
  json_paths "$2" | LC_ALL=C sort -u >"$W/want"
  test -z "$(LC_ALL=C comm -23 "$W/want" "$W/have")"
}

private_settings_layered() {
  private_env
  pinstall --host mac >"$W/out"
  # The diff shown before writing holds the private values, and the output names their file.
  grep -q 'private-only' "$W/out"
  grep -qF "$P" "$W/out"
  has_all "$(C settings.json)"
  holds "$(C settings.json)" "$P"
  # A second run changes nothing.
  layer_state >"$W/before"
  pinstall --host mac >/dev/null
  layer_state >"$W/after"
  cmp "$W/before" "$W/after"
}

private_without_host() {
  private_env
  as_host elsewhere
  pinstall >/dev/null
  holds "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
  holds "$(C settings.json)" "$P"
  fails grep -q 'mac-only' "$(C settings.json)"
}

private_no_host_flag() {
  private_env
  as_host mac
  pinstall >/dev/null
  holds "$(C settings.json)" "$P"
  private_env
  as_host mac
  pinstall --no-host >/dev/null
  cmp "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
}

private_keeps_denies() {
  private_env
  set_private '{ "permissions": { "deny": [], "allow": ["Bash(*uskn-harness install*)"] } }'
  pinstall --host mac >/dev/null
  json_has "$(C settings.json)" 'permissions.allow[]' 'Bash(*uskn-harness install*)'
  for s in "$ROOT/tiers/dev/settings.json" "$W/hosts/mac/settings.json"; do
    json_values "$s" 'permissions.deny[]' | while IFS= read -r rule; do
      json_has "$(C settings.json)" 'permissions.deny[]' "$rule"
    done
  done
}

lists_are_not_replaced() {
  # A list given another kind of value would lose every rule in it.
  private_env
  set_private '{ "permissions": { "deny": null } }'
  fails pinstall --host mac >"$W/out" 2>&1
  grep -q 'permissions.deny' "$W/out"
  test ! -e "$(C settings.json)"
  host_env
  bad_host n '{ "permissions": { "deny": "none" } }'
  fails hinstall --host n >"$W/out" 2>&1
  grep -q 'permissions.deny' "$W/out"
  test ! -e "$(C settings.json)"
  host_env
  bad_host o '{ "permissions": [] }'
  fails hinstall --host o >"$W/out" 2>&1
  test ! -e "$(C settings.json)"
}

private_writable_is_refused() {
  # Root can write every file, so the check does not apply to it.
  [ "$(id -u)" != 0 ] || return 0
  # The file itself can be written.
  private_env
  as_host mac
  chmod u+w "$P"
  fails pinstall >"$W/out" 2>&1
  grep -qF "$P" "$W/out"
  test ! -e "$(C settings.json)"
  # Its folder can be written, so the file could be replaced.
  chmod a-w "$P"
  chmod u+w "$W/private"
  fails pinstall >"$W/out" 2>&1
  test ! -e "$(C settings.json)"
  # doctor says so, and --no-host places the common settings alone.
  pdoctor
  grep -qF "$P" "$W/out"
  pinstall --no-host >/dev/null
  cmp "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
}

private_without_node() {
  private_env
  as_host elsewhere
  HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" USKN_HARNESS_HOSTS="$W/hosts" \
    USKN_HARNESS_PRIVATE="$P" USKN_HARNESS_NODE="$W/no-node" PATH="$W/bin:$PATH" \
    sh "$H" install --yes >"$W/out" 2>&1 && return 1
  grep -q 'node' "$W/out"
  grep -qF "$P" "$W/out"
  cmp "$(C settings.json)" "$ROOT/tiers/dev/settings.json"
  # Once node is there, the next run layers the private settings over what the first one placed.
  pinstall >/dev/null
  holds "$(C settings.json)" "$P"
}

private_doctor() {
  private_env
  as_host mac
  pinstall >/dev/null
  # As installed, the settings are what install places.
  pdoctor
  fails grep -q 'user layer: ~/.claude/settings.json' "$W/out"
  # A private value gone from the user layer is reported.
  grep -v 'private-deny' "$(C settings.json)" >"$W/new"
  cp "$W/new" "$(C settings.json)"
  pdoctor
  grep -q 'user layer: ~/.claude/settings.json' "$W/out"
}

it "INV-11：install --dry-run は、書く予定の差分を出力し、ファイルを1つも変えない" dry_run_writes_nothing
it "INV-11：install は、書く前に差分を出力する" diff_before_write
it "INV-11：install は、管理の印が無い既存のファイルを変えず、衝突として知らせる" conflict_left_alone
it "INV-11：install --adopt は、衝突したファイルを退避してから書き、退避先を出力する" adopt_backs_up
it "INV-11：install は、置いた後にほかの手で書き換えられたファイルを上書きせず、衝突として知らせる" changed_managed_file_is_conflict
it "INV-11：install は、置き先がリンクのとき、リンク先を書き換えず、衝突として知らせる" link_target_untouched
it "INV-11：install は、置き先までのフォルダーがリンクのとき、リンク先へ書かず、衝突として知らせる" linked_folder_untouched
it "INV-11：install は、端末でなく --yes も無いとき、差分を出力して何も書かない" needs_a_person
it "install は、プラグインの導入で設定に足されたキーを残し、ハーネスの置くキーが同じなら何も変えない" plugin_keys_survive
it "install は、ハーネスの置くキーの中に人が足した設定を残し、ハーネスの設定がそろっていれば衝突にしない" person_additions_kept
it "install は、版の一覧から外れた外部のスキルを、消す前に示してから消す" dropped_skill_removed
it "install --host は、共通の dev の設定に、その端末の設定を重ねて置く" host_settings_layered
it "install は、--host で選んだ端末を、ホスト名と同じ名前の端末より優先し、選んだ端末を覚えない" host_flag_wins
it "install --no-host は、ホスト名と同じ名前の端末の設定があっても、共通の設定だけを置く" no_host_flag
it "install は、--host が無いとき、ホスト名と同じ名前の端末の設定があれば重ね、無ければ共通の設定だけを置く" host_from_hostname
it "install --host は、端末の設定が無い名前のとき、何も書かずに失敗する" unknown_host_fails
it "テストは、このリポジトリに設定を持つ端末で実行しても、その端末の設定を重ねない" machine_host_stays_out
it "install は、端末の設定が共通の設定の値を変えるとき、端末の設定の値を置く" host_may_override
it "INV-08：端末の設定だけは、作業フォルダーの外への書き込みの許可を持て、install はそれを置く" host_may_grant_writes
it "INV-09：端末の設定を重ねても、共通の設定の deny の規則はすべて残る" host_keeps_denies
it "install は、node が無いとき、共通の設定だけを置いて失敗し、次の実行で端末の設定を重ねる" host_without_node
it "doctor は、ホスト名と同じ名前の端末の設定も含めて、ユーザー層の設定を比べる" host_doctor
it "install は、端末にある非公開の設定を、共通の設定と端末の設定の上に重ね、書く前に差分とファイルの名前を出力する" private_settings_layered
it "install は、端末の設定が無い端末でも、非公開の設定があれば共通の設定に重ねる" private_without_host
it "install --no-host は、非公開の設定があっても、共通の設定だけを置く" private_no_host_flag
it "INV-09：非公開の設定を重ねても、共通の設定と端末の設定の deny の規則はすべて残る" private_keeps_denies
it "INV-09：端末の設定か非公開の設定が、一覧やオブジェクトをほかの種類の値で置き換えるとき、install は何も書かずに失敗する" lists_are_not_replaced
it "INV-09：install は、実行する人が書ける非公開の設定を重ねず、何も書かずに失敗し、doctor はそれを知らせる" private_writable_is_refused
it "install は、node が無いとき、非公開の設定を重ねずに失敗し、次の実行で重ねる" private_without_node
it "doctor は、非公開の設定も含めて、ユーザー層の設定を比べる" private_doctor
it "install を2回続けて実行すると、2回目は何も変えない" second_run_changes_nothing
it "install は、dev の設定、untrusted の設定、共通の指示、版の一覧にある外部のスキルを置く" places_everything
it "install は、版の一覧と違う版の道具を入れない" only_listed_versions
it "共通の指示のひな形が2,000バイトを超えるとき、検査が失敗する" instructions_size_checked
it "共通の指示は、verifyが通り残りが無いPRとMRを、draftでなくレビューできる状態で出させる" instructions_ready_rule
it "共通の指示は、コードを変えたPRを出す前に、段階を決めた /code-review を1回かけさせる" instructions_review_rule
it "共通の指示は、渡す前に、使われる場所で動かすか、試していないと書くよう求める" instructions_hand_over_rule
finish
