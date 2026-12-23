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

it "capture は、端末の設定を重ねた値を、手で変えたものとみなさない" host_values_are_not_changes
it "capture は、端末の設定があるとき、手で足した設定を端末の設定へ、手で消した規則を共通の設定から取り込む" additions_go_to_host
it "capture --no-host は、手で足した設定を共通の設定へ取り込む" no_host_goes_to_common
finish
