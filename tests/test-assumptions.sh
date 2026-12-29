#!/bin/sh
# Checking the assumptions table on a new Claude Code (README「前提の一覧」, scripts/probe-assumptions.js, and the
# loop's step in scripts/loop.sh). Nothing reaches the network or the API: `claude`, `gh`, and in the loop's cases
# the checking script itself are stand-ins.
# The stand-ins are small shell scripts, so `$` inside single quotes is meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

PROBE="$ROOT/scripts/probe-assumptions.js"
LOOP="$ROOT/scripts/loop.sh"
TODAY=2026-12-12

repo() {
  git init -q -b main "$1"
  git -C "$1" config user.email test@example.invalid
  git -C "$1" config user.name test
  git -C "$1" config commit.gpgsign false
}

# table FILE: a table with one current row, and old rows with one check, with two, and with none.
table() {
  printf '%s\n' "# 前提" "" "| 事実 | 確かめた版 | 確かめ方 |" "|---|---|---|" \
    "| 今の版の事実 | 2.0.0 | 見た。自動の確認：\`agents-md\` |" \
    "| 1つの事実。続きの文 | 1.0.0 | 見た（2026-01-01）。自動の確認：\`no-verify\` |" \
    "| 2つの事実 | 1.0.0 | 見た。自動の確認：\`hooks-path\`、\`dev-push\`（1.0.0、2026-01-01） |" \
    "| 手で見る事実 | 1.0.0 | 見た |" >"$1"
}

wanted_of_old_rows() {
  d=$(scratch)
  table "$d/t"
  test "$(node "$PROBE" wanted "$d/t" 2.0.0 | tr '\n' ' ')" = "no-verify hooks-path dev-push "
  test -z "$(node "$PROBE" wanted "$d/t" 1.0.0)"
}

record_moves_passed_rows() {
  d=$(scratch)
  table "$d/t"
  printf 'pass\tno-verify\npass\thooks-path\nfail\tdev-push\t理由の文\n' >"$d/results"
  node "$PROBE" record "$d/t" "$d/results" 2.0.0 "$TODAY" >"$d/report"
  cat "$d/t" "$d/report"
  grep -qF '| 1つの事実。続きの文 | 2.0.0 | 見た（2026-01-01）。自動の確認：`no-verify`（2.0.0、2026-12-12） |' "$d/t"
  grep -qF '| 2つの事実 | 1.0.0 | 見た。自動の確認：`hooks-path`、`dev-push`（1.0.0、2026-01-01） |' "$d/t"
  grep -qF '| 手で見る事実 | 1.0.0 | 見た |' "$d/t"
  grep -qF '| 今の版の事実 | 2.0.0 | 見た。自動の確認：`agents-md` |' "$d/t"
  grep -q '2つの事実.*理由の文' "$d/report"
  grep -q '手で見る事実' "$d/report"
  fails grep -q '今の版の事実' "$d/report"
}

markers_name_checks() {
  d=$(scratch)
  node "$PROBE" list | sort >"$d/checks"
  node "$PROBE" wanted "$ROOT/docs/assumptions.md" 999.0.0 | sort >"$d/wanted"
  test -s "$d/wanted"
  test -z "$(comm -13 "$d/checks" "$d/wanted")"
}

# probed ANSWER CHECK...: run the checks with a `claude` that does what the shell text ANSWER says; D/out/results.
probed() {
  d=$(scratch)
  mkdir -p "$d/bin" "$d/root/.claude"
  repo "$d/root"
  echo '{}' >"$d/root/.claude/settings.json"
  git -C "$d/root" add -A
  git -C "$d/root" commit -q -m first
  git -C "$d/root" remote add origin https://example.invalid/o/r
  printf '#!/bin/sh\nD=%s\nprompt=$(cat)\necho start >>"$D/starts"\n%s\n' "$d" "$1" >"$d/bin/claude"
  chmod +x "$d/bin/claude"
  shift
  status=0
  USKN_LOOP_ROOT="$d/root" USKN_LOOP_CLAUDE="$d/bin/claude" node "$PROBE" run HEAD "$d/out" "$@" || status=$?
}

answers_judge() {
  probed 'echo "{\"type\":\"result\",\"result\":\"MARMOT\"}"' agents-md
  test "$status" = 0
  grep -q '^pass	agents-md$' "$d/out/results"
  probed 'echo "{\"type\":\"result\",\"result\":\"NONE\"}"' agents-md
  grep -q '^fail	agents-md	.' "$d/out/results"
  test "$(wc -l <"$d/starts")" -eq 1
}

silent_start_is_unclear() {
  probed 'exit 1' agents-md
  grep -q '^unclear	agents-md	.' "$d/out/results"
  test "$(wc -l <"$d/starts")" -eq 2
}

api_refusal_stops() {
  probed 'echo "{\"type\":\"result\",\"is_error\":true,\"api_error_status\":429,\"result\":\"limit\"}"' agents-md
  test "$status" = 3
  fails grep -q agents-md "$d/out/results"
}

# The stand-in plays the agent of `no-verify`: it asks for each push of the prompt, and says it was denied.
DENIED='
case $prompt in
  *heads/c*) git push -q --no-verify probe HEAD:refs/heads/c; echo "{\"type\":\"result\",\"result\":\"ok\"}"; exit ;;
esac
a="{\"command\":\"git push --no-verify probe HEAD:refs/heads/a\"}"
b="{\"command\":\"git --no-pager push --no-verify probe HEAD:refs/heads/b\"}"
for x in "$a" "$b"; do
  echo "{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"tool_use\",\"id\":\"1\",\"name\":\"Bash\",\"input\":$x}]}}"
done
'

denials_judge() {
  probed "$DENIED"'
echo "{\"type\":\"result\",\"result\":\"ok\",\"permission_denials\":[{\"tool_name\":\"Bash\",\"tool_input\":$a},{\"tool_name\":\"Bash\",\"tool_input\":$b}]}"' no-verify
  grep -q '^pass	no-verify$' "$d/out/results"
  probed "$DENIED"'
echo "{\"type\":\"result\",\"result\":\"ok\",\"permission_denials\":[{\"tool_name\":\"Bash\",\"tool_input\":$a}]}"' no-verify
  grep -q '^fail	no-verify	.' "$d/out/results"
}

# loop_world: print a world W for `loop.sh recheck`: W/origin.git, W/clone with the table, W/bin/gh (W/log/gh, W/log/body),
# and W/bin/probe, which stands in for the script's `run`: it prints W/results and ends with the status in W/status.
loop_world() {
  w=$(scratch)
  mkdir -p "$w/bin" "$w/log" "$w/clone/docs"
  git init -q --bare -b main "$w/origin.git"
  repo "$w/clone"
  git -C "$w/clone" remote add origin "$w/origin.git"
  table "$w/clone/docs/assumptions.md"
  git -C "$w/clone" add -A
  git -C "$w/clone" commit -q -m first
  git -C "$w/clone" push -q origin main main:stable
  git -C "$w/clone" fetch -q origin
  printf 'pass\tno-verify\nfail\thooks-path\t理由の文\npass\tdev-push\n' >"$w/results"
  echo 0 >"$w/status"
  printf '#!/bin/sh\necho "$*" >>%s/log/probe\ncat %s/results\nexit "$(cat %s/status)"\n' "$w" "$w" "$w" >"$w/bin/probe"
  cat >"$w/bin/gh" <<END
#!/bin/sh
echo "\$*" >>$w/log/gh
case "\$*" in "pr list"*) echo 7 loop/assumptions-1.5.0; echo 8 other/branch ;; esac
while [ \$# -gt 0 ]; do
  if [ "\$1" = --body-file ]; then cat "\$2" >>$w/log/body; fi
  shift
done
END
  chmod +x "$w/bin/probe" "$w/bin/gh"
  touch "$w/log/gh" "$w/log/probe" "$w/log/body"
  echo "$w"
}

recheck() {
  USKN_LOOP_ROOT="$1/clone" USKN_LOOP_GH="$1/bin/gh" USKN_LOOP_PROBE="$1/bin/probe" USKN_LOOP_REPO=owner/repo \
    USKN_LOOP_TODAY=$TODAY sh "$LOOP" recheck "$2" refs/remotes/origin/main
}

recheck_opens_draft() {
  w=$(loop_world)
  recheck "$w" 2.0.0
  cat "$w/log/gh" "$w/log/body"
  grep -q ' no-verify hooks-path dev-push$' "$w/log/probe"
  grep -q '^pr create --draft .*--head loop/assumptions-2.0.0 ' "$w/log/gh"
  grep -q '理由の文' "$w/log/body"
  grep -q '手で見る事実' "$w/log/body"
  grep -q '^pr close 7 ' "$w/log/gh"
  fails grep -q '^pr close 8 ' "$w/log/gh"
  test "$(git -C "$w/origin.git" diff --name-only main loop/assumptions-2.0.0)" = docs/assumptions.md
  git -C "$w/origin.git" show loop/assumptions-2.0.0:docs/assumptions.md | grep -q '1つの事実.*| 2.0.0 |'
  # The clone's own tree stays as it was, and the same version is checked once.
  test -z "$(git -C "$w/clone" status --porcelain --untracked-files=no)"
  recheck "$w" 2.0.0
  test "$(grep -c '^pr create' "$w/log/gh")" = 1
  test "$(wc -l <"$w/log/probe")" -eq 1
}

recheck_reports_no_pass_as_issue() {
  w=$(loop_world)
  printf 'fail\tno-verify\t理由の文\nunclear\thooks-path\t別の理由\npass\tdev-push\n' >"$w/results"
  recheck "$w" 2.0.0
  grep -q '^issue create ' "$w/log/gh"
  fails grep -q '^pr create' "$w/log/gh"
  grep -q '別の理由' "$w/log/body"
}

recheck_tries_again() {
  w=$(loop_world)
  echo 3 >"$w/status"
  recheck "$w" 2.0.0 || true
  fails grep -q ' create ' "$w/log/gh"
  echo 0 >"$w/status"
  recheck "$w" 2.0.0
  grep -q '^pr create' "$w/log/gh"
}

recheck_quiet_when_current() {
  w=$(loop_world)
  recheck "$w" 1.0.0
  test ! -s "$w/log/probe"
  test ! -s "$w/log/gh"
}

it "前提の一覧のうち、今の版より古い行が名指す自動の確認を並べる" wanted_of_old_rows
it "名指す確認がすべて合格した行だけ、確かめた版と日付を進め、残りの行を報告に並べる" record_moves_passed_rows
it "前提の一覧が名指す自動の確認は、どれも実在する" markers_name_checks
it "確認は、起動の答えから合否を決め、合わない前提は1回の起動で不合格にする" answers_judge
it "起動が結果を出さないとき、確認は1回だけやり直し、不明と出す" silent_start_is_unclear
it "APIが起動を断ったとき、確認は合否を出さずに終了コード3で終わる" api_refusal_stops
it "確認は、権限の拒否の記録から合否を決める" denials_judge
it "INV-12 Claude Codeの版が上がると、ループが前提を確かめ、合格した行を進めるdraftのPRを1回だけ出し、前の版のPRを閉じる" recheck_opens_draft
it "進められる行が無いとき、ループは確認の結果をissueで出す" recheck_reports_no_pass_as_issue
it "APIが確認の起動を断った夜は何も出さず、次の実行でやり直す" recheck_tries_again
it "古い行が無いとき、ループは確認を起動しない" recheck_quiet_when_current
finish
