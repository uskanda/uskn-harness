#!/bin/sh
# `uskn-harness update`: pull the latest main into the clone, then install, update the harness's plugin, and trust
# what doctor reports, in one run. Every case runs on a clone of this tree, an empty HOME, an empty version list,
# and a stand-in for claude that records its arguments, so nothing is fetched from the network.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
unset CLAUDECODE

# setup_env: in $W, an origin holding this tree on main, a clone of it, a HOME, and a stand-in claude.
setup_env() {
  W=$(scratch)
  mkdir -p "$W/origin" "$W/home" "$W/bin" "$W/nohosts"
  : >"$W/versions.txt"
  (cd "$ROOT" && tar --exclude ./.git --exclude ./.tools --exclude ./.harness -cf - .) | (cd "$W/origin" && tar -xf -)
  git -C "$W/origin" init -q
  git -C "$W/origin" checkout -q -b main
  git -C "$W/origin" config user.email test@example.invalid
  git -C "$W/origin" config user.name test
  git -C "$W/origin" config commit.gpgsign false
  git -C "$W/origin" add -A
  git -C "$W/origin" commit -q -m base
  git clone -q "$W/origin" "$W/clone"
  git -C "$W/clone" config user.email test@example.invalid
  git -C "$W/clone" config user.name test
  git -C "$W/clone" config commit.gpgsign false
  printf '#!/bin/sh\necho "$*" >>"%s/claude.log"\n' "$W" >"$W/bin/claude"
  chmod +x "$W/bin/claude"
}

# unregistered_claude: a stand-in claude on which the harness's marketplace and plugin are not registered yet, as
# on a machine where only the settings declare the marketplace: update fails until add, and update until install.
unregistered_claude() {
  cat >"$W/bin/claude" <<EOF
#!/bin/sh
echo "\$*" >>"$W/claude.log"
case "\$*" in
  "plugin marketplace add "*) touch "$W/market" ;;
  "plugin install "*) touch "$W/plugin" ;;
  "plugin marketplace update "*) test -e "$W/market" || { echo "Marketplace not found" >&2; exit 1; } ;;
  "plugin update "*) test -e "$W/plugin" || { echo "Plugin not found" >&2; exit 1; } ;;
esac
EOF
  chmod +x "$W/bin/claude"
}

# new_commit: a commit on origin's main that the clone does not have yet.
new_commit() {
  echo next >"$W/origin/next.txt"
  git -C "$W/origin" add next.txt
  git -C "$W/origin" commit -q -m next
}

# update ARGS...: the clone's command, as a person runs it; away from a terminal.
update() {
  HOME="$W/home" PATH="$W/bin:$PATH" USKN_HARNESS_VERSIONS="$W/versions.txt" USKN_HARNESS_HOSTS="$W/nohosts" \
    sh "$W/clone/bin/uskn-harness" update "$@" </dev/null
}

pulls_installs_updates() {
  setup_env
  new_commit
  update --yes >"$W/out" 2>&1
  test "$(git -C "$W/clone" rev-parse HEAD)" = "$(git -C "$W/origin" rev-parse HEAD)"
  test -f "$W/home/.claude/settings.json"
  test -f "$W/home/.claude/CLAUDE.md"
  sed -n 1p "$W/claude.log" | grep -qx 'plugin marketplace update uskn-harness'
  sed -n 2p "$W/claude.log" | grep -qx 'plugin update uskn-harness@uskn-harness'
}

runs_pulled_version() {
  setup_env
  # The pulled script announces itself before it does anything; the one that pulled does not.
  {
    head -n 1 "$W/origin/bin/uskn-harness"
    echo 'echo pulled-version-runs >&2'
    tail -n +2 "$W/origin/bin/uskn-harness"
  } >"$W/script"
  cp "$W/script" "$W/origin/bin/uskn-harness"
  git -C "$W/origin" commit -q -am 'announce'
  update --yes >"$W/out" 2>&1
  grep -q pulled-version-runs "$W/out"
}

registers_when_missing() {
  setup_env
  unregistered_claude
  update --yes >"$W/out" 2>&1
  grep -qx 'plugin marketplace add uskanda/uskn-harness#main' "$W/claude.log"
  grep -qx 'plugin install uskn-harness@uskn-harness' "$W/claude.log"
  grep -q 'nothing to trust' "$W/out"
}

dirty_clone_refused() {
  setup_env
  new_commit
  echo edit >>"$W/clone/README.md"
  before=$(git -C "$W/clone" rev-parse HEAD)
  fails update --yes >"$W/out" 2>&1
  grep -q 'uncommitted' "$W/out"
  test "$(git -C "$W/clone" rev-parse HEAD)" = "$before"
  test ! -e "$W/home/.claude/settings.json"
  test ! -e "$W/claude.log"
}

other_branch_refused() {
  setup_env
  new_commit
  git -C "$W/clone" checkout -q -b stable
  before=$(git -C "$W/clone" rev-parse HEAD)
  fails update --yes >"$W/out" 2>&1
  grep -q 'not main' "$W/out"
  test "$(git -C "$W/clone" rev-parse HEAD)" = "$before"
  test ! -e "$W/home/.claude/settings.json"
}

detached_follows_main() {
  setup_env
  # dotfiles hold the clone at stable, detached; update still brings it to the latest main.
  git -C "$W/clone" checkout -q --detach HEAD
  git -C "$W/clone" branch -q -D main
  new_commit
  update --yes >"$W/out" 2>&1
  test "$(git -C "$W/clone" symbolic-ref --short HEAD)" = main
  test "$(git -C "$W/clone" rev-parse HEAD)" = "$(git -C "$W/origin" rev-parse HEAD)"
  test -s "$W/claude.log"
}

detached_keeps_local_main() {
  setup_env
  # A local main with a commit origin lacks is not reset: the pull fails and nothing is written.
  echo mine >"$W/clone/mine.txt"
  git -C "$W/clone" add mine.txt
  git -C "$W/clone" commit -q -m mine
  git -C "$W/clone" checkout -q --detach HEAD~1
  new_commit
  mine=$(git -C "$W/clone" rev-parse main)
  fails update --yes >"$W/out" 2>&1
  test "$(git -C "$W/clone" rev-parse main)" = "$mine"
  test ! -e "$W/home/.claude/settings.json"
}

needs_a_person() {
  setup_env
  new_commit
  fails update >"$W/out" 2>&1
  test ! -e "$W/home/.claude/settings.json"
  test ! -e "$W/claude.log"
}

trust_not_given_by_yes() {
  setup_env
  mkdir -p "$W/home/.claude/skills/mine"
  printf '%s\n' '---' 'name: mine' 'description: Mine.' '---' 'Mine.' >"$W/home/.claude/skills/mine/SKILL.md"
  fails update --yes >"$W/out" 2>&1
  grep -q 'uskn-harness trust mine' "$W/out"
  test ! -e "$W/home/.claude/uskn-harness/trusted"
  test -s "$W/claude.log"
}

nothing_to_trust() {
  setup_env
  update --yes >"$W/out" 2>&1
  grep -q 'nothing to trust' "$W/out"
}

refused_under_claude() {
  setup_env
  new_commit
  before=$(git -C "$W/clone" rev-parse HEAD)
  (export CLAUDECODE=1 && fails update --yes) >"$W/out" 2>&1
  grep -q 'refusing' "$W/out"
  test "$(git -C "$W/clone" rev-parse HEAD)" = "$before"
  test ! -e "$W/home/.claude/settings.json"
}

it "update は、cloneに最新のmainを取り込み、install、marketplace の更新、プラグインの更新をこの順に行う" pulls_installs_updates
it "update は、取り込んだ後の版の uskn-harness で残りを行う" runs_pulled_version
it "update は、marketplace とプラグインが未登録のとき、main の参照で登録してプラグインを入れる" registers_when_missing
it "update は、cloneの作業ツリーにコミットしていない変更があるとき、何も取り込まず何も書かずに失敗する" dirty_clone_refused
it "update は、cloneが main 以外のブランチにあるとき、何も取り込まず何も書かずに失敗する" other_branch_refused
it "update は、cloneが detached のとき、main に切り替えて最新のmainを取り込む" detached_follows_main
it "update は、detached から切り替える main に origin に無いコミットがあるとき、main を変えず何も書かずに失敗する" detached_keeps_local_main
it "INV-11：update は、端末でなく --yes も無いとき、install で何も書かず、プラグインも更新しない" needs_a_person
it "update --yes は、doctor の挙げた物を信頼として記録せず、打つべき trust のコマンドを示して失敗する" trust_not_given_by_yes
it "update は、doctor の挙げる物が無いとき、信頼するものは無いと出力して成功する" nothing_to_trust
it "update は、Claude Code の起動したシェルでは、何も取り込まず何も書かずに失敗する" refused_under_claude
finish
