#!/bin/sh
# INV-12: the pins of the external skills and plugins, moved, proposed, and merged by the nightly loop
# (README「固定の更新」). Every case builds a small world under $TMPDIR: an upstream with one plugin, a bare origin, the
# loop's clone, and a stand-in for `gh` that writes down how it was called. Nothing reaches the network.
# The tests write Markdown with backticks, so backticks inside single quotes are meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

URL=https://github.com/owner/repo/pull/7

# commit REPO FILE TEXT: commit TEXT as FILE in REPO; print the new commit.
commit() {
  mkdir -p "$(dirname "$1/$2")"
  printf '%s\n' "$3" >"$1/$2"
  git -C "$1" add -A
  git -C "$1" commit -q -m change
  git -C "$1" rev-parse HEAD
}

# repo DIR: a new repository.
repo() {
  git init -q -b main "$1"
  git -C "$1" config user.email test@example.invalid
  git -C "$1" config user.name test
  git -C "$1" config commit.gpgsign false
}

# world: print a new world W.
#   W/up          the upstream of the plugin p, in its folder p
#   W/origin.git  bare; its main pins p at the upstream's first commit, W/base
#   W/clone       the loop's clone; W/state, its records
#   W/bin/gh      answers `pr view` with W/pr-state, `pr create` with a URL, and a question about the checks of the
#                 commit that a loop's branch is at with a line of W/checks, a new one each time until the last;
#                 `pr merge` moves origin's main to the commit it was told to match; W/log/gh holds the calls, and
#                 W/log/body the last body
world() {
  w=$(scratch)
  mkdir -p "$w/bin" "$w/log" "$w/clone"
  repo "$w/up"
  commit "$w/up" p/SKILL.md 'Build first.' >"$w/base"
  git init -q --bare -b main "$w/origin.git"
  repo "$w/clone"
  git -C "$w/clone" remote add origin "$w/origin.git"
  base=$(cat "$w/base")
  mkdir -p "$w/clone/.claude-plugin"
  printf '%s\n' '{' '  "name": "m",' '  "owner": { "name": "t" },' '  "plugins": [' \
    "    { \"name\": \"p\", \"source\": { \"source\": \"git-subdir\", \"url\": \"file://$w/up\", \"path\": \"p\", \"sha\": \"$base\" } }" \
    '  ]' '}' >"$w/clone/.claude-plugin/marketplace.json"
  commit "$w/clone" versions.txt "# kind name ref checksum checked platform url
optional p $base - 2026-12-01 - file://$w/up#p" >/dev/null
  git -C "$w/clone" push -q origin main
  echo OPEN >"$w/pr-state"
  echo success >"$w/checks"
  : >"$w/log/gh"
  cat >"$w/bin/gh" <<GH
#!/bin/sh
W=$w
URL=$URL
GH
  cat >>"$w/bin/gh" <<'GH'
printf '%s\n' "$*" >>"$W/log/gh"
call="$1 $2"
while [ $# -gt 0 ]; do
  case $1 in
    --body-file) cat "$2" >"$W/log/body" ;;
    --match-head-commit) commit=$2 ;;
  esac
  shift
done
case $call in
  "pr view") cat "$W/pr-state" ;;
  "api repos/owner/repo/commits/"*/check-runs)
    commit=${call%/check-runs}
    [ -n "$(git -C "$W/origin.git" for-each-ref --points-at "${commit##*/}" refs/heads/loop)" ] || exit 1
    sed -n 1p "$W/checks"
    [ "$(wc -l <"$W/checks")" -le 1 ] || { sed 1d "$W/checks" >"$W/checks.new" && mv "$W/checks.new" "$W/checks"; }
    ;;
  "pr create") echo "$URL" ;;
  "pr merge") git -C "$W/origin.git" update-ref refs/heads/main "$commit" ;;
esac
GH
  chmod +x "$w/bin/gh"
  echo "$w"
}

# night W DATE: the step of one night.
night() {
  git -C "$1/clone" fetch -q origin
  USKN_LOOP_ROOT="$1/clone" USKN_LOOP_STATE="$1/state" USKN_LOOP_GH="$1/bin/gh" USKN_LOOP_REPO=owner/repo \
    USKN_LOOP_TODAY=$2 USKN_LOOP_PAUSE=0 USKN_NAMES_NPM="file://$1/npm" \
    sh "$ROOT/scripts/loop-pins.sh" 2>"$1/log/err"
}

# calls W PATTERN: print how many calls of gh match PATTERN.
calls() {
  grep -c -- "$2" "$1/log/gh" || true
}

records_new_commits() {
  w=$(world)
  base=$(cat "$w/base")
  echo "skill gone $base - 2026-12-01 - file://$w/nowhere#x" >>"$w/clone/versions.txt"
  git -C "$w/clone" commit -q -am two
  git -C "$w/clone" push -q origin main
  night "$w" 2026-12-01
  night "$w" 2026-12-02
  new=$(commit "$w/up" p/SKILL.md 'Build first, then test.')
  night "$w" 2026-12-03
  printf '%s\n' "2026-12-01 file://$w/up $base" "2026-12-03 file://$w/up $new" >"$w/want"
  diff "$w/want" "$w/state/loop/upstreams"
  grep -q 'could not read .*nowhere' "$w/log/err"
}

# proposed W: a world whose loop opened a pull request on 2026-12-15; the commit it would move the pin to is in W/new.
proposed() {
  w=$(world)
  night "$w" 2026-12-01
  commit "$w/up" p/SKILL.md 'Build first, then test.' >"$w/new"
  night "$w" 2026-12-02
  night "$w" 2026-12-08
  # Seen on the 2nd, it has not been out for seven days on the 8th, the day of the next weekly run.
  test ! -s "$w/log/gh"
  night "$w" 2026-12-15
  echo "$w"
}

proposes_pins_alone() {
  w=$(proposed)
  cat "$w/log/gh" "$w/log/body"
  test "$(calls "$w" .)" = 1
  test "$(calls "$w" '^pr create ')" = 1
  fails grep -q -- --draft "$w/log/gh"
  new=$(cat "$w/new")
  branch=refs/heads/loop/pins-2026-12-15
  git -C "$w/origin.git" show "$branch:versions.txt" | grep -q "^optional p $new - 2026-12-15 "
  git -C "$w/origin.git" show "$branch:.claude-plugin/marketplace.json" | grep -q "\"sha\": \"$new\""
  test "$(git -C "$w/origin.git" diff --name-only main "$branch" | tr '\n' ' ')" = ".claude-plugin/marketplace.json versions.txt "
  git -C "$w/origin.git" log -1 --format=%B "$branch" | grep -q '^Test-Exempt: config: '
  grep -q "| p | optional | .*/compare/$(cat "$w/base")\.\.\.$new) | 2026-12-02 | 1 |" "$w/log/body"
  # The next nights open no other one while it is open.
  echo failure >"$w/checks"
  night "$w" 2026-12-16
  night "$w" 2026-12-22
  test "$(calls "$w" '^pr create ')" = 1
}

merges_checked_commit() {
  w=$(proposed)
  commit=$(git -C "$w/origin.git" rev-parse refs/heads/loop/pins-2026-12-15)
  before=$(git -C "$w/origin.git" rev-parse main)
  # The checks do not come to an end, one failed, or GitHub cancelled one; or there are none.
  for outcomes in 'running success' 'failure success' 'cancelled success' ''; do
    echo "$outcomes" >"$w/checks"
    night "$w" 2026-12-16
    test "$(git -C "$w/origin.git" rev-parse main)" = "$before"
  done
  test "$(calls "$w" '^pr merge ')" = 0
  # A night does not wait on one that failed.
  : >"$w/log/gh"
  echo 'failure running' >"$w/checks"
  night "$w" 2026-12-16
  test "$(calls "$w" '^api ')" = 1
  # They come to an end while the night waits.
  printf '%s\n' '' running 'cancelled success' 'running success' success >"$w/checks"
  night "$w" 2026-12-17
  grep '^pr merge ' "$w/log/gh" | grep -q -- "$URL .*--match-head-commit $commit"
  fails grep -q -- '--admin' "$w/log/gh"
  test "$(git -C "$w/origin.git" rev-parse main)" = "$commit"
  # The loop that follows sees the new main.
  test "$(git -C "$w/clone" rev-parse refs/remotes/origin/main)" = "$commit"
  # Nothing is left to merge, and nothing newer to propose.
  : >"$w/log/gh"
  night "$w" 2026-12-18
  night "$w" 2026-12-25
  test ! -s "$w/log/gh"
}

# A job that a pull request does not run (the macOS one of this repository) is listed as skipped, beside the ones
# that ran.
skipped_check_does_not_hold() {
  w=$(proposed)
  commit=$(git -C "$w/origin.git" rev-parse refs/heads/loop/pins-2026-12-15)
  before=$(git -C "$w/origin.git" rev-parse main)
  # Skipped ones alone are no check that passed, and a failure beside one still counts.
  for outcomes in skipped 'failure skipped success' 'running skipped success'; do
    echo "$outcomes" >"$w/checks"
    night "$w" 2026-12-16
    test "$(git -C "$w/origin.git" rev-parse main)" = "$before"
  done
  echo 'skipped success' >"$w/checks"
  night "$w" 2026-12-17
  grep '^pr merge ' "$w/log/gh" | grep -q -- "$URL .*--match-head-commit $commit"
  test "$(git -C "$w/origin.git" rev-parse main)" = "$commit"
}

# GitHub merges only a branch that holds the newest main, so the loop takes it in, and waits for the checks again.
takes_main_in() {
  w=$(proposed)
  branch=refs/heads/loop/pins-2026-12-15
  one=$(git -C "$w/origin.git" rev-parse "$branch")
  main=$(commit "$w/clone" other.txt 'Another change.')
  git -C "$w/clone" push -q origin main
  # One night the push does not get through, and the next one the checks do not.
  mkdir -p "$w/origin.git/hooks"
  printf '%s\n' '#!/bin/sh' 'exit 1' >"$w/origin.git/hooks/pre-receive"
  chmod +x "$w/origin.git/hooks/pre-receive"
  night "$w" 2026-12-16
  test "$(git -C "$w/origin.git" rev-parse "$branch")" = "$one"
  rm "$w/origin.git/hooks/pre-receive"
  echo running >"$w/checks"
  night "$w" 2026-12-17
  test "$(calls "$w" '^pr merge ')" = 0
  two=$(git -C "$w/origin.git" rev-parse "$branch")
  test "$(git -C "$w/origin.git" log -1 --format=%P "$two")" = "$one $main"
  echo success >"$w/checks"
  night "$w" 2026-12-18
  grep '^pr merge ' "$w/log/gh" | grep -q -- "--match-head-commit $two"
  test "$(git -C "$w/origin.git" rev-parse main)" = "$two"
  git -C "$w/origin.git" show "$two:versions.txt" | grep -q "^optional p $(cat "$w/new") "
  test "$(git -C "$w/origin.git" show "$two:other.txt")" = 'Another change.'
}

# Neither a conflict with main nor a commit that a person added to the branch is merged, or stops the night.
others_change_not_merged() {
  for what in conflict commit; do
    w=$(proposed)
    if [ "$what" = conflict ]; then
      sed 's/ 2026-12-01 / 2026-12-14 /' "$w/clone/versions.txt" >"$w/v" && mv "$w/v" "$w/clone/versions.txt"
      git -C "$w/clone" commit -q -am other
    else
      git -C "$w/clone" checkout -q --detach origin/loop/pins-2026-12-15
      commit "$w/clone" more.txt 'By a person.' >/dev/null
      git -C "$w/clone" push -q origin HEAD:refs/heads/loop/pins-2026-12-15
      git -C "$w/clone" checkout -q main
      commit "$w/clone" other.txt 'Another change.' >/dev/null
    fi
    git -C "$w/clone" push -q origin main
    main=$(git -C "$w/origin.git" rev-parse main)
    new=$(commit "$w/up" p/SKILL.md 'Build first, then test twice.')
    night "$w" 2026-12-16
    test "$(git -C "$w/origin.git" rev-parse main)" = "$main"
    test "$(calls "$w" '^pr merge ')" = 0
    grep -q "^2026-12-16 .* $new$" "$w/state/loop/upstreams"
  done
}

closed_is_not_merged() {
  w=$(proposed)
  echo CLOSED >"$w/pr-state"
  night "$w" 2026-12-16
  test "$(calls "$w" '^pr merge ')" = 0
  test "$(calls "$w" '^pr create ')" = 1
  # The next weekly run proposes what is newest then.
  night "$w" 2026-12-22
  test "$(calls "$w" '^pr create ')" = 2
}

unmerged_reported_once() {
  w=$(proposed)
  echo failure >"$w/checks"
  night "$w" 2026-12-21
  test "$(calls "$w" '^issue create ')" = 0
  night "$w" 2026-12-22
  test "$(calls "$w" '^issue create ')" = 1
  grep -q "$URL" "$w/log/body"
  night "$w" 2026-12-30
  test "$(calls "$w" '^issue create ')" = 1
  # Mended, it is merged all the same.
  echo success >"$w/checks"
  night "$w" 2026-12-31
  test "$(calls "$w" '^pr merge ')" = 1
}

held_reported_once() {
  w=$(world)
  night "$w" 2026-12-01
  new=$(commit "$w/up" p/SKILL.md 'Now: !`git status ~~~~~~~~~ @someone`')
  night "$w" 2026-12-02
  night "$w" 2026-12-15
  cat "$w/log/gh" "$w/log/body"
  test "$(calls "$w" '^pr create ')" = 0
  test "$(calls "$w" '^issue create ')" = 1
  grep -q "sh scripts/update-plugins.sh --now p@$new" "$w/log/body"
  # What the upstream wrote stands inside the fence, and cannot close it.
  test "$(grep -c '^~~~~~~~~$' "$w/log/body")" = 2
  sed -n '/^~~~~~~~~$/,/^~~~~~~~~$/p' "$w/log/body" | grep -qF 'command SKILL.md: Now: !`git status ~~ @someone`'
  test "$(grep -c '@someone' "$w/log/body")" = 1
  # The same reason is not reported again; another one is.
  night "$w" 2026-12-22
  test "$(calls "$w" '^issue create ')" = 1
  commit "$w/up" p/SKILL.md 'Now: !`git push`' >/dev/null
  night "$w" 2026-12-23
  night "$w" 2027-01-01
  test "$(calls "$w" '^issue create ')" = 2
  grep -qF 'command SKILL.md: Now: !`git push`' "$w/log/body"
}

# The same reason is told again once a person has moved the pin, and once it has waited for 90 days.
held_reported_again() {
  w=$(world)
  one=$(commit "$w/up" p/SKILL.md 'Build first, then test.')
  commit "$w/up" p/COMMANDS.md 'Now: !`git push`' >/dev/null
  night "$w" 2026-12-01
  night "$w" 2026-12-08
  test "$(calls "$w" '^issue create ')" = 1
  # A person takes the part of the change that is good.
  for f in versions.txt .claude-plugin/marketplace.json; do
    sed "s/$(cat "$w/base")/$one/" "$w/clone/$f" >"$w/f" && cp "$w/f" "$w/clone/$f"
  done
  git -C "$w/clone" commit -q -am moved
  git -C "$w/clone" push -q origin main
  night "$w" 2026-12-15
  test "$(calls "$w" '^issue create ')" = 2
  grep -q "/compare/$one\.\.\." "$w/log/body"
  night "$w" 2027-03-14
  test "$(calls "$w" '^issue create ')" = 2
  night "$w" 2027-03-21
  test "$(calls "$w" '^issue create ')" = 3
  night "$w" 2027-03-28
  test "$(calls "$w" '^issue create ')" = 3
}

# broken W: main's marketplace and version list differ, which stops a run of update-plugins.sh on the way.
broken() {
  sed 's/"sha": "[0-9a-f]*"/"sha": "0000000000000000000000000000000000000000"/' "$1/clone/.claude-plugin/marketplace.json" \
    >"$1/m" && mv "$1/m" "$1/clone/.claude-plugin/marketplace.json"
  git -C "$1/clone" commit -q -am broken
  git -C "$1/clone" push -q origin main
}

# A run of update-plugins.sh that stops on the way moves nothing, is reported once, and is tried again the next night.
stopped_run_reported_once() {
  w=$(proposed)
  echo CLOSED >"$w/pr-state"
  broken "$w"
  night "$w" 2026-12-22
  test "$(calls "$w" '^pr create ')" = 1
  test "$(calls "$w" '^issue create ')" = 1
  night "$w" 2026-12-23
  test "$(calls "$w" '^issue create ')" = 1
  git -C "$w/clone" revert --no-edit HEAD >/dev/null
  git -C "$w/clone" push -q origin main
  night "$w" 2026-12-24
  test "$(calls "$w" '^pr create ')" = 2
  # What the run before it held is not told again after it.
  w=$(world)
  commit "$w/up" p/SKILL.md 'Now: !`git push`' >/dev/null
  night "$w" 2026-12-01
  night "$w" 2026-12-08
  test "$(calls "$w" '^issue create ')" = 1
  broken "$w"
  night "$w" 2026-12-15
  test "$(calls "$w" '^issue create ')" = 2
  git -C "$w/clone" revert --no-edit HEAD >/dev/null
  git -C "$w/clone" push -q origin main
  night "$w" 2026-12-16
  test "$(calls "$w" '^issue create ')" = 2
  # One that stops again later is told again.
  broken "$w"
  night "$w" 2026-12-23
  test "$(calls "$w" '^issue create ')" = 3
}

# An upstream that goes on changing brings other files into the same reason every week.
detail_not_told_again() {
  w=$(world)
  commit "$w/up" p/a.sh one >/dev/null
  commit "$w/up" p/b.sh one >/dev/null
  night "$w" 2026-12-01
  rm "$w/up/p/a.sh"
  commit "$w/up" p/c.sh two >/dev/null
  night "$w" 2026-12-08
  test "$(calls "$w" '^pr create ')" = 0
  test "$(calls "$w" '^issue create ')" = 1
  grep -q 'taken back.*p/a\.sh' "$w/log/body"
  rm "$w/up/p/b.sh"
  commit "$w/up" p/c.sh three >/dev/null
  night "$w" 2026-12-15
  night "$w" 2026-12-22
  test "$(calls "$w" '^issue create ')" = 1
}

it "夜のループは、外部のスキルとプラグインの上流の新しいコミットを見つけた日を記録し、読めない上流は飛ばす" records_new_commits
it "INV-12：夜のループが外部の固定を動かすPRは、固定の2つのファイルだけを変え、1つずつ、週に1回まで出る" proposes_pins_alone
it "INV-12：夜のループは、外部の固定を動かすPRを、検査がすべて通った後に、自分がpushしたコミットのままでだけマージする" merges_checked_commit
it "夜のループは、外部の固定を動かすPRで、PRでは動かさずに飛ばされた検査を待たず、落ちた検査にも数えない" skipped_check_does_not_hold
it "夜のループは、外部の固定を動かすPRに、マージの前に最新のmainを取り込み、検査をもう一度待つ" takes_main_in
it "INV-12：夜のループは、mainとぶつかるPRと、人がコミットを足したPRをマージせず、上流の記録を続ける" others_change_not_merged
it "外部の固定を動かすPRを人が閉じると、夜のループはマージせず、次の週に作り直す" closed_is_not_merged
it "外部の固定を動かすPRを1週間マージできないとき、夜のループはissueで1回だけ知らせる" unmerged_reported_once
it "検査に当たって固定を動かさなかった版を、夜のループが理由ごとに1回だけissueで知らせ、上流の文章を囲みの中に置く" held_reported_once
it "動かさなかった理由が同じでも、人が固定を動かした後と、90日たった後には、夜のループがもう一度知らせる" held_reported_again
it "固定を動かす実行が途中で止まったとき、夜のループは何も動かさず、1回だけ知らせて、次の夜にやり直す" stopped_run_reported_once
it "動かさなかった理由が同じで、当たったファイルだけが違うとき、夜のループはもう一度知らせない" detail_not_told_again
finish
