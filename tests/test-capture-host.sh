#!/bin/sh
# `uskn-harness capture` on a machine with settings of its own under hosts/: the user layer holds the common
# settings with the host's layered over them, so what the host's settings hold is not a change, a setting the
# machine adds goes to the host's settings, and a rule removed by hand is removed from the common settings.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

cfg() {
  git -C "$1" config user.email test@example.invalid
  git -C "$1" config user.name test
  git -C "$1" config commit.gpgsign false
}

# setup_env: as in test-capture.sh, with hosts/probe/settings.json in the copy and the user layer holding the
# common settings with it layered over them.
setup_env() {
  W=$(scratch)
  mkdir -p "$W/src/hosts/probe" "$W/bin" "$W/home/.claude/uskn-harness/untrusted"
  for d in bin scripts tiers templates; do cp -R "$ROOT/$d" "$W/src/$d"; done
  cp "$ROOT/versions.txt" "$ROOT/harness.conf" "$W/src/"
  printf '%s\n' '{' '  "model": "probe-model",' '  "permissions": {' '    "allow": [' '      "Bash(host-only *)"' \
    '    ]' '  }' '}' >"$W/src/hosts/probe/settings.json"
  git init -q -b main "$W/src"
  cfg "$W/src"
  git -C "$W/src" add -A
  git -C "$W/src" commit -q -m 最初のコミット
  git clone -q --bare "$W/src" "$W/origin.git"
  git clone -q "$W/origin.git" "$W/harness"
  cfg "$W/harness"
  C=$W/home/.claude
  node "$W/harness/scripts/merge-settings.js" "$W/harness/tiers/dev/settings.json" \
    "$W/harness/hosts/probe/settings.json" probe >"$C/settings.json"
  cp "$W/harness/tiers/untrusted/settings.json" "$C/uskn-harness/untrusted/settings.json"
  cp "$W/harness/templates/user/instructions.md" "$C/CLAUDE.md"
  printf '%s\n' settings.json uskn-harness/untrusted/settings.json CLAUDE.md >"$C/uskn-harness/managed"
  cat >"$W/bin/gh" <<EOS
#!/bin/sh
printf '%s\n' "\$*" >>"$W/gh.log"
EOS
  chmod +x "$W/bin/gh"
}

capture() {
  (cd "$W/harness" && HOME="$W/home" PATH="$W/bin:$PATH" sh bin/uskn-harness capture "$@")
}

pushed_branch() {
  git -C "$W/origin.git" for-each-ref --format='%(refname:short)' 'refs/heads/capture/*'
}

on_branch() {
  git -C "$W/origin.git" show "$(pushed_branch):$1"
}

json_true() {
  node -e "const s = JSON.parse(require('fs').readFileSync(0, 'utf8')); if (!($1)) process.exit(1)"
}

edit_settings() {
  node -e "
    const fs = require('fs'); const f = process.argv[1];
    const s = JSON.parse(fs.readFileSync(f, 'utf8'));
    $1
    fs.writeFileSync(f, JSON.stringify(s, null, 2) + '\n');
  " "$C/settings.json"
}

host_values_are_not_changes() {
  setup_env
  capture --host probe --yes >"$W/out" 2>&1
  grep -q 'nothing to carry' "$W/out"
  test -z "$(pushed_branch)"
}

additions_go_to_host() {
  setup_env
  edit_settings 's.permissions.allow.push("Bash(added-here *)"); s.permissions.deny = s.permissions.deny.filter((r) => r !== "Bash(*uskn-harness init*)");'
  capture --host probe --yes >"$W/out" 2>&1
  on_branch hosts/probe/settings.json | json_true 's.permissions.allow.includes("Bash(added-here *)") && s.model === "probe-model"'
  on_branch tiers/dev/settings.json | json_true '!s.permissions.allow.includes("Bash(added-here *)")'
  on_branch tiers/dev/settings.json | json_true '!s.permissions.deny.includes("Bash(*uskn-harness init*)")'
  on_branch tiers/dev/settings.json | json_true '!("model" in s)'
}

no_host_goes_to_common() {
  setup_env
  edit_settings 's.permissions.allow.push("Bash(added-here *)");'
  # Without the host, the host's values in the user layer are changes too.
  capture --no-host --yes >"$W/out" 2>&1
  on_branch tiers/dev/settings.json | json_true 's.permissions.allow.includes("Bash(added-here *)")'
  on_branch hosts/probe/settings.json | json_true '!s.permissions.allow.includes("Bash(added-here *)")'
}

# set_private JSON: the private settings of this machine, in $P, are JSON. Neither the file nor its folder can
# be written by the person running the test, as when an administrator placed them. The folder can be written
# again once the case ends, so that whoever clears $TMPDIR can remove it.
set_private() {
  P=$W/private/settings.json
  _locked="${_locked:-}
$W/private"
  trap unlock EXIT
  mkdir -p "$W/private"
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

# with_private: private settings, layered over the user layer as install layers them. One of their rules is a
# rule of the common settings too.
with_private() {
  set_private '{
  "permissions": { "allow": ["Bash(private-only *)"], "deny": ["Bash(*uskn-harness init*)"] },
  "autoMode": { "allow": ["Merging in the repository hidden-name is approved"] }
}'
  node "$W/harness/scripts/merge-settings.js" "$C/settings.json" "$P" private >"$W/merged"
  cp "$W/merged" "$C/settings.json"
}

# pcapture ARGS...: capture on a machine whose private settings are $P.
pcapture() {
  (cd "$W/harness" && HOME="$W/home" USKN_HARNESS_PRIVATE="$P" PATH="$W/bin:$PATH" \
    sh bin/uskn-harness capture "$@")
}

# no_private FILE...: no FILE holds a value that only the private settings hold.
no_private() {
  fails grep -q -e 'private-only' -e 'hidden-name' "$@"
}

private_values_are_not_changes() {
  setup_env
  with_private
  pcapture --host probe --yes >"$W/out" 2>&1
  grep -q 'nothing to carry' "$W/out"
  test -z "$(pushed_branch)"
  # Without the host, the host's values are changes, and the private ones still are not.
  pcapture --no-host --dry-run >"$W/out" 2>&1
  grep -q 'host-only' "$W/out"
  no_private "$W/out"
}

private_values_stay_out_of_the_branch() {
  setup_env
  with_private
  # By hand: one private rule removed, one rule added, and a key added beside a private one.
  edit_settings 's.permissions.allow = s.permissions.allow.filter((r) => r !== "Bash(private-only *)"); s.permissions.allow.push("Bash(added-here *)"); s.autoMode.environment = (s.autoMode.environment || []).concat(["Added by hand"]);'
  pcapture --host probe --yes >"$W/out" 2>&1
  on_branch hosts/probe/settings.json | json_true 's.permissions.allow.includes("Bash(added-here *)")'
  on_branch hosts/probe/settings.json | json_true 's.autoMode.environment.includes("Added by hand")'
  on_branch hosts/probe/settings.json >"$W/host.json"
  on_branch tiers/dev/settings.json >"$W/dev.json"
  git -C "$W/origin.git" log -1 --format=%B "$(pushed_branch)" >"$W/message"
  no_private "$W/out" "$W/host.json" "$W/dev.json" "$W/message"
}

shared_rule_removed_by_hand_is_carried() {
  setup_env
  with_private
  # The private settings hold this rule of the common settings too; removing it by hand is still a change.
  edit_settings 's.permissions.deny = s.permissions.deny.filter((r) => r !== "Bash(*uskn-harness init*)");'
  pcapture --host probe --yes >"$W/out" 2>&1
  on_branch tiers/dev/settings.json | json_true '!s.permissions.deny.includes("Bash(*uskn-harness init*)")'
  no_private "$W/out"
}

# pinstall: a person's install on this machine, with its private settings.
pinstall() {
  : >"$W/versions.txt"
  (cd "$W/harness" && HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" USKN_HARNESS_PRIVATE="$P" \
    PATH="$W/bin:$PATH" sh bin/uskn-harness install --yes --host probe)
}

values_once_private_are_not_carried() {
  setup_env
  set_private '{ "permissions": { "allow": ["Bash(private-only *)"] }, "env": { "HIDDEN": "hidden-name" } }'
  pinstall >/dev/null
  json_true 's.permissions.allow.includes("Bash(private-only *)") && s.env.HIDDEN === "hidden-name"' <"$C/settings.json"
  # The values leave the private settings; install keeps what the user layer holds, so they stay there.
  set_private '{ "permissions": { "allow": ["Bash(other-private *)"] } }'
  pcapture --host probe --yes >"$W/out" 2>&1
  grep -q 'nothing to carry' "$W/out"
  no_private "$W/out"
  # Nor once the private settings are gone.
  chmod u+w "$W/private"
  rm -f "$P"
  pcapture --host probe --yes >"$W/out" 2>&1
  grep -q 'nothing to carry' "$W/out"
  no_private "$W/out"
  test -z "$(pushed_branch)"
}

it "capture は、端末の設定を重ねた値を、手で変えたものとみなさない" host_values_are_not_changes
it "capture は、端末の設定があるとき、手で足した設定を端末の設定へ、手で消した規則を共通の設定から取り込む" additions_go_to_host
it "capture --no-host は、手で足した設定を共通の設定へ取り込む" no_host_goes_to_common
it "capture は、非公開の設定が持つ値を、--no-host でも、手で変えたものとみなさない" private_values_are_not_changes
it "capture は、非公開の設定の値を手で消しても、その値をブランチにもコミットの文にも書かず、手で足した値だけを取り込む" private_values_stay_out_of_the_branch
it "capture は、共通の設定と非公開の設定の両方にある規則を手で消したとき、共通の設定から消す" shared_rule_removed_by_hand_is_carried
it "capture は、install が重ねた非公開の設定の値を、その値が非公開の設定から消えた後も取り込まない" values_once_private_are_not_carried
finish
