#!/bin/sh
# What follows a run of the verify workflow that did not pass (README「CI」). The workflow after-verify starts this
# once for each attempt of such a run:
#   again    GitHub cancels a job that no hosted runner takes ("The job was not acquired by Runner of type hosted
#            even after multiple attempts"). macOS arm64 runners run short, so verify (macos-15) often ends that
#            way without having run a step. A run whose jobs that did not pass were all cancelled that way is
#            started again, at most three times. A job that failed for another reason would fail again, so a run
#            with one stays as it is.
#   report   A run on a push to main that is not started again is reported as an issue, once for its commit; a
#            later attempt that does not pass either is added to that issue. A pull request does not run macOS, so
#            this is where a failure on macOS shows.
# What GitHub does not answer stays unknown. An unknown never starts a run again, and never keeps a run on main
# from being reported: a second issue for a commit is better than none.
# Usage: ci-after-run.sh
#   REPO          owner/name of the repository
#   RUN_ID, RUN_ATTEMPT, RUN_EVENT, RUN_BRANCH, RUN_COMMIT, RUN_URL, RUN_CONCLUSION
#                 the run and its attempt, as the workflow_run event names them
#   USKN_CI_GH    the GitHub CLI (default: gh)
# It needs no clone: all it knows comes from these variables and from GitHub.
set -eu
: "${REPO:?}" "${RUN_ID:?}" "${RUN_ATTEMPT:?}"
# Only the report needs the rest; a run without a branch name is no push to main.
RUN_EVENT=${RUN_EVENT:-}
RUN_BRANCH=${RUN_BRANCH:-}
RUN_COMMIT=${RUN_COMMIT:-}
RUN_URL=${RUN_URL:-}
gh=${USKN_CI_GH:-gh}
# The first attempt and three more.
LAST_ATTEMPT=4
UNASSIGNED='ランナーが付かなかった'
tmp=$(mktemp -d "${TMPDIR:-/tmp}/uskn-ci-after-run.XXXXXX")
trap 'rm -rf "$tmp"' EXIT INT TERM

say() {
  echo "ci-after-run: $*" >&2
}

# The jobs of this attempt that did not pass: ID CONCLUSION NAME, a line each.
if ! "$gh" api "repos/$REPO/actions/runs/$RUN_ID/attempts/$RUN_ATTEMPT/jobs?per_page=100" \
  --jq '.jobs[] | select(.conclusion != "success" and .conclusion != "skipped") | "\(.id) \(.conclusion) \(.name)"' \
  >"$tmp/jobs"; then
  say "the jobs could not be read"
  : >"$tmp/jobs"
fi

# What happened to each of them, as the rows of a table.
all_unassigned=yes
: >"$tmp/rows"
while read -r id conclusion name; do
  unassigned=$("$gh" api "repos/$REPO/check-runs/$id/annotations" \
    --jq 'any(.[]; .message | contains("not acquired by Runner"))' </dev/null) || unassigned=unknown
  if [ "$unassigned" = true ]; then
    say "no runner took: $name"
    printf '| %s | %s |\n' "$name" "$UNASSIGNED"
  else
    say "$conclusion: $name"
    all_unassigned=no
    printf '| %s | %s |\n' "$name" "\`$conclusion\`"
  fi >>"$tmp/rows"
done <"$tmp/jobs"
if [ ! -s "$tmp/rows" ]; then
  # No job to name: the run started none, as when GitHub does not accept the workflow file, or the jobs could not
  # be read.
  say "no job to name"
  all_unassigned=no
  printf '| %s | %s |\n' '（ジョブが1つも始まらなかったか、ジョブを読めなかった）' "\`${RUN_CONCLUSION:-unknown}\`" \
    >"$tmp/rows"
fi

if [ "$all_unassigned" = yes ] && [ "$RUN_ATTEMPT" -lt "$LAST_ATTEMPT" ]; then
  if "$gh" api -X POST "repos/$REPO/actions/runs/$RUN_ID/rerun-failed-jobs" >/dev/null; then
    say "started the run again (attempt $RUN_ATTEMPT of $LAST_ATTEMPT ended)"
    exit 0
  fi
  say "the run could not be started again"
fi
if [ "$RUN_EVENT" != push ] || [ "$RUN_BRANCH" != main ]; then
  say "not a push to main; nothing to report"
  exit 0
fi

{
  echo "| ジョブ | 結果 |"
  echo "|---|---|"
  cat "$tmp/rows"
  echo
  echo "実行の記録：$RUN_URL/attempts/$RUN_ATTEMPT"
} >"$tmp/table"

# One issue for a commit, found by its title among the open ones.
short=$(printf '%s' "$RUN_COMMIT" | cut -c1-7)
title="mainのCIが通らなかった：$short"
number=
if "$gh" issue list --repo "$REPO" --state open --limit 1000 --json number,title \
  --jq '.[] | "\(.number) \(.title)"' >"$tmp/open"; then
  number=$(awk -v title="$title" '{ n = $1; sub(/^[^ ]* /, ""); if ($0 == title) { print n; exit } }' "$tmp/open")
else
  say "the open issues could not be listed"
fi
if [ -n "$number" ]; then
  {
    echo "${RUN_ATTEMPT}回目の実行も、通らなかった。"
    echo
    cat "$tmp/table"
  } >"$tmp/comment"
  "$gh" issue comment "$number" --repo "$REPO" --body-file "$tmp/comment"
  say "added to the issue $number"
  exit 0
fi
{
  echo "\`main\` のコミット \`$RUN_COMMIT\` で、CIの \`verify\` が通らなかった（${RUN_ATTEMPT}回目の実行）。"
  echo
  cat "$tmp/table"
  echo
  echo "- 結果が「${UNASSIGNED}」のジョブは、検査されていない。GitHubの画面で再実行するか、その系統の端末で \`make verify\` を実行して確かめる。"
  echo "- ほかの結果のジョブは、実行の記録を読み、直すPRを出す。"
  echo "- 後の実行も通らなかったときは、\`after-verify\` のワークフローが、このissueに書き足す。通ったときは、人かエージェントがこのissueを閉じる。"
  echo
  echo "PRでは、macOSのジョブを実行しない（README「CI」）。そのため、macOSでの失敗は、\`main\` へのpushの後に、このissueで分かる。"
} >"$tmp/body"
"$gh" issue create --repo "$REPO" --title "$title" --body-file "$tmp/body"
say "reported: $title"
