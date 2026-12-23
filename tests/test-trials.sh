#!/bin/sh
# The trials (README「お試しの部品」): external plugins the owner installs by hand until a deadline, after which the
# improvement loop asks whether to keep each one. Nothing reaches the network: `gh` is a stand-in.
# The tests write small shell scripts, so `$` inside single quotes is meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

TRIALS="$ROOT/scripts/trials.sh"

# world: print a new world W: W/clone with docs/parts.md holding two trials, one due 2027-01-31 and one due
# 2027-03-31, and a part without a deadline; W/bin/gh writes its arguments to W/log/gh and its body to W/log/body.
world() {
  w=$(scratch)
  mkdir -p "$w/bin" "$w/log" "$w/clone/docs"
  git init -q -b main "$w/clone"
  git -C "$w/clone" config user.email test@example.invalid
  git -C "$w/clone" config user.name test
  git -C "$w/clone" config commit.gpgsign false
  printf '%s\n' "# 部品台帳" "" "| 部品 | 仮説 | センサー | 退役の条件 | 所有者の指定 |" "|---|---|---|---|---|" \
    '| `plugin/skills/alpha` | 仮説 | `eval: answer` | 条件 |  |' \
    '| `early@uskn-harness` | 仮説 | `eval: answer` | 始めた日 2026-12-24、期限 2027-01-31。使わなければ外す |  |' \
    '| `late@uskn-harness` | 仮説 | `eval: answer` | 始めた日 2026-12-24、期限 2027-03-31。使わなければ外す |  |' \
    >"$w/clone/docs/parts.md"
  git -C "$w/clone" add -A
  git -C "$w/clone" commit -q -m first
  cat >"$w/bin/gh" <<GH
#!/bin/sh
W=$w
GH
  cat >>"$w/bin/gh" <<'GH'
printf '%s\n' "$*" >>"$W/log/gh"
while [ $# -gt 0 ]; do
  if [ "$1" = --body-file ]; then cat "$2" >>"$W/log/body"; fi
  shift
done
GH
  chmod +x "$w/bin/gh"
  echo "$w"
}

# notify W TODAY: the loop's call on the world's commit, on TODAY.
notify() {
  USKN_LOOP_ROOT="$1/clone" USKN_LOOP_STATE="$1/state" USKN_LOOP_GH="$1/bin/gh" USKN_LOOP_REPO=owner/repo \
    USKN_LOOP_TODAY="$2" sh "$TRIALS" notify "$(git -C "$1/clone" rev-parse HEAD)"
}

expired_listed() {
  w=$(world)
  USKN_LOOP_TODAY=2027-01-31 sh "$TRIALS" expired "$w/clone/docs/parts.md" >"$w/out"
  test ! -s "$w/out"
  USKN_LOOP_TODAY=2027-02-01 sh "$TRIALS" expired "$w/clone/docs/parts.md" >"$w/out"
  test "$(cat "$w/out")" = "early@uskn-harness 2027-01-31"
}

expired_reported_once() {
  w=$(world)
  notify "$w" 2027-01-15
  test ! -e "$w/log/gh"
  notify "$w" 2027-02-01
  test "$(grep -c '^issue create' "$w/log/gh")" -eq 1
  grep -q 'early@uskn-harness' "$w/log/body"
  fails grep -q 'late@uskn-harness' "$w/log/body"
  grep -q 'https://github.com/owner/repo/issues/70' "$w/log/body"
  # The same list is not reported again; a trial newly past its deadline is.
  notify "$w" 2027-02-02
  test "$(grep -c '^issue create' "$w/log/gh")" -eq 1
  notify "$w" 2027-04-01
  test "$(grep -c '^issue create' "$w/log/gh")" -eq 2
  grep -q 'late@uskn-harness' "$w/log/body"
}

loop_calls_trials() {
  grep -q 'trials\.sh" notify "\$main"' "$ROOT/scripts/loop.sh"
}

it "お試しの期限の検査は、退役の条件の期限の日を過ぎたお試しだけを挙げる" expired_listed
it "期限を過ぎたお試しを、夜のループがissue 70への案内と一緒にissueで1回だけ知らせる" expired_reported_once
it "1日1回のループの実行は、mainのコミットでお試しの期限を調べる" loop_calls_trials
finish
