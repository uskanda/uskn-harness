#!/bin/sh
# `uskn-harness capture`: it carries the changes a person made by hand in the user layer back into the harness,
# as a branch cut from main and a pull request. Every case runs on its own HOME, its own clone of a copy of this
# repository, and a bare repository as origin; `gh` is a stand-in that logs its arguments.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# setup_env: in $W, a clone $W/harness of a copy of this repository whose origin is $W/origin.git, a HOME
# $W/home holding the user layer as install leaves it, and a `gh` stand-in first on PATH.
setup_env() {
  W=$(scratch)
  mkdir -p "$W/src" "$W/bin" "$W/home/.claude/uskn-harness/untrusted"
  for d in bin scripts tiers templates; do cp -R "$ROOT/$d" "$W/src/$d"; done
  cp "$ROOT/versions.txt" "$ROOT/harness.conf" "$W/src/"
  git init -q -b main "$W/src"
  g "$W/src" add -A
  g "$W/src" commit -q -m 最初のコミット
  git clone -q --bare "$W/src" "$W/origin.git"
  git clone -q "$W/origin.git" "$W/harness"
  cfg "$W/harness"
  C=$W/home/.claude
  cp "$W/harness/tiers/dev/settings.json" "$C/settings.json"
  cp "$W/harness/tiers/untrusted/settings.json" "$C/uskn-harness/untrusted/settings.json"
  cp "$W/harness/templates/user/instructions.md" "$C/CLAUDE.md"
  printf '%s\n' settings.json uskn-harness/untrusted/settings.json CLAUDE.md >"$C/uskn-harness/managed"
  : >"$C/uskn-harness/installed"
  cat >"$W/bin/gh" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >>"$W/gh.log"
echo https://github.com/example/uskn-harness/pull/1
EOF
  chmod +x "$W/bin/gh"
}

cfg() {
  git -C "$1" config user.email test@example.invalid
  git -C "$1" config user.name test
  git -C "$1" config commit.gpgsign false
}

g() {
  cfg "$1"
  git -C "$@"
}

capture() {
  (cd "$W/harness" && HOME="$W/home" PATH="$W/bin:$PATH" sh bin/uskn-harness capture "$@")
}

# The branch capture pushed to origin, and a file on it.
pushed_branch() {
  git -C "$W/origin.git" for-each-ref --format='%(refname:short)' 'refs/heads/capture/*'
}

on_branch() {
  git -C "$W/origin.git" show "$(pushed_branch):$1"
}

# json_true EXPRESSION: node evaluates EXPRESSION on `s`, the JSON read on stdin; it must be true.
json_true() {
  node -e "const s = JSON.parse(require('fs').readFileSync(0, 'utf8')); if (!($1)) process.exit(1)"
}

# The person removes a deny rule from settings.json and adds a line to CLAUDE.md.
edit_by_hand() {
  node -e '
    const fs = require("fs"); const f = process.argv[1];
    const s = JSON.parse(fs.readFileSync(f, "utf8"));
    s.permissions.deny = s.permissions.deny.filter((r) => r !== "Bash(*uskn-harness init*)");
    s.permissions.allow.push("Bash(make verify)");
    fs.writeFileSync(f, JSON.stringify(s, null, 2) + "\n");
  ' "$C/settings.json"
  echo '- 手で足した行。' >>"$C/CLAUDE.md"
}

carries_changes_as_pr() {
  setup_env
  edit_by_hand
  head_before=$(git -C "$W/harness" rev-parse HEAD)
  capture --yes >"$W/out" 2>&1
  test -n "$(pushed_branch)"
  on_branch tiers/dev/settings.json | json_true '!s.permissions.deny.includes("Bash(*uskn-harness init*)")'
  on_branch tiers/dev/settings.json | json_true 's.permissions.allow.includes("Bash(make verify)")'
  on_branch tiers/dev/settings.json | json_true 's.permissions.deny.includes("Bash(*uskn-harness install*)")'
  on_branch templates/user/instructions.md | grep -qxF -- '- 手で足した行。'
  git -C "$W/origin.git" log -1 --format=%B "$(pushed_branch)" | grep -q '^Test-Exempt: config: '
  grep -q 'pr create' "$W/gh.log"
  grep -q -- "--head $(pushed_branch)" "$W/gh.log"
  # The clone install reads from stays as it was.
  test "$(git -C "$W/harness" rev-parse HEAD)" = "$head_before"
  test -z "$(git -C "$W/harness" status --porcelain)"
}

# main moved after this clone was installed: a rule main added is not in the user layer, and is not a removal.
three_way_against_main() {
  setup_env
  node -e '
    const fs = require("fs"); const f = process.argv[1];
    const s = JSON.parse(fs.readFileSync(f, "utf8"));
    s.permissions.deny.push("Bash(*added-on-main*)");
    fs.writeFileSync(f, JSON.stringify(s, null, 2) + "\n");
  ' "$W/src/tiers/dev/settings.json"
  g "$W/src" commit -q -am 'mainで規則を足す'
  git -C "$W/src" push -q "$W/origin.git" main
  edit_by_hand
  capture --yes >"$W/out" 2>&1
  on_branch tiers/dev/settings.json | json_true 's.permissions.deny.includes("Bash(*added-on-main*)")'
  on_branch tiers/dev/settings.json | json_true '!s.permissions.deny.includes("Bash(*uskn-harness init*)")'
}

dry_run_writes_nothing() {
  setup_env
  edit_by_hand
  capture --dry-run >"$W/out" 2>&1
  grep -qF 'Bash(*uskn-harness init*)' "$W/out"
  grep -qF -- '手で足した行' "$W/out"
  test -z "$(pushed_branch)"
  test ! -e "$W/gh.log"
  test -z "$(git -C "$W/harness" branch --list 'capture/*')"
}

needs_a_person() {
  setup_env
  edit_by_hand
  fails capture </dev/null >"$W/out" 2>&1
  grep -qF 'Bash(*uskn-harness init*)' "$W/out"
  test -z "$(pushed_branch)"
  test ! -e "$W/gh.log"
}

nothing_to_carry() {
  setup_env
  capture --yes >"$W/out" 2>&1
  test -z "$(pushed_branch)"
  test ! -e "$W/gh.log"
}

# A change the person marked as theirs alone stays in the user layer.
local_only_kept() {
  setup_env
  edit_by_hand
  capture --dry-run >"$W/out" 2>&1
  grep -F 'Bash(make verify)' "$W/out" | sed 's/^  //' | head -n 1 |
    awk -v r=settings.json '{ print r "\t" $0 }' >"$C/uskn-harness/local-only"
  test -s "$C/uskn-harness/local-only"
  capture --yes >"$W/out" 2>&1
  on_branch tiers/dev/settings.json | json_true '!s.permissions.allow.includes("Bash(make verify)")'
  on_branch tiers/dev/settings.json | json_true '!s.permissions.deny.includes("Bash(*uskn-harness init*)")'
}

# An external skill comes from its own repository at a pinned commit; its local edit is reported, not carried.
external_skill_reported() {
  setup_env
  mkdir -p "$C/skills/probe"
  echo original >"$C/skills/probe/SKILL.md"
  echo skills/probe/SKILL.md >>"$C/uskn-harness/managed"
  printf '%s\t%s\n' skills/probe/SKILL.md "$(cksum <"$C/skills/probe/SKILL.md")" >"$C/uskn-harness/sums"
  echo edited >"$C/skills/probe/SKILL.md"
  capture --yes >"$W/out" 2>&1
  grep -q 'skills/probe/SKILL.md' "$W/out"
  test -z "$(pushed_branch)"
}

it "capture は、ユーザー層で手で変えた設定と共通の指示を、mainから切ったブランチのコミットにしてPRを作り、cloneの作業ツリーを変えない" carries_changes_as_pr
it "capture は、installの後にmainで足された設定を、手で消したものとみなさない" three_way_against_main
it "capture --dry-run は、取り込む変更を出力し、ブランチもPRも作らない" dry_run_writes_nothing
it "capture は、端末でなく --yes も無いとき、取り込む変更を出力して何も書かない" needs_a_person
it "capture は、手で変えたものが無いとき、ブランチもPRも作らない" nothing_to_carry
it "capture は、手元だけに残すと記録した変更を取り込まない" local_only_kept
it "capture は、手で変えた外部のスキルを取り込まず、そのことを知らせる" external_skill_reported
finish
