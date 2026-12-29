#!/bin/sh
# What follows a run of the verify workflow that did not pass (README「CI」): scripts/ci-after-run.sh starts a run
# again when no runner took its jobs, and reports a run on a push to main as an issue. Every case has a stand-in for
# `gh` that writes down how it was called. Nothing reaches the network.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

COMMIT=0123456789abcdef0123456789abcdef01234567
TITLE='mainのCIが通らなかった：0123456'
RUN=https://github.com/owner/repo/actions/runs/7
UNASSIGNED='ランナーが付かなかった'
WORKFLOW=$ROOT/.github/workflows/after-verify.yml

# world: a new $W.
#   $W/bin/gh      answers a question about the jobs of an attempt of the run 7 with $W/jobs (ID CONCLUSION NAME, a
#                  line for each job that did not pass); one about a job's annotations with `true` when
#                  $W/unassigned lists the job, as for a job that no runner took; and a list of the open issues with
#                  $W/issues (NUMBER TITLE, a line each). $W/log holds the calls; $W/title and $W/body, the issue it
#                  was told to open; $W/comment, the comment it was told to add.
#   $W/fail        a file named jobs, annotations, rerun or list here makes that kind of call fail, as when GitHub
#                  does not answer.
world() {
  W=$(scratch)
  mkdir -p "$W/bin" "$W/fail"
  : >"$W/log"
  : >"$W/jobs"
  : >"$W/unassigned"
  : >"$W/issues"
  cat >"$W/bin/gh" <<GH
#!/bin/sh
W=$W
GH
  cat >>"$W/bin/gh" <<'GH'
printf '%s\n' "$*" >>"$W/log"
# works KIND: the call goes on unless the world says that calls of KIND fail.
works() {
  [ ! -e "$W/fail/$1" ] || exit 1
}
case "$1 $2" in
  "api repos/owner/repo/actions/runs/7/attempts/"*)
    works jobs
    cat "$W/jobs"
    ;;
  "api repos/owner/repo/check-runs/"*)
    works annotations
    id=${2#repos/owner/repo/check-runs/}
    if grep -qx "${id%/annotations}" "$W/unassigned"; then echo true; else echo false; fi
    ;;
  "api -X") works rerun ;;
  "issue list")
    works list
    cat "$W/issues"
    ;;
  "issue create" | "issue comment")
    kind=$2
    while [ $# -gt 0 ]; do
      case $1 in
        --title) printf '%s\n' "$2" >"$W/title" ;;
        --body-file) if [ "$kind" = create ]; then cat "$2" >"$W/body"; else cat "$2" >"$W/comment"; fi ;;
      esac
      shift
    done
    ;;
esac
GH
  chmod +x "$W/bin/gh"
}

# ended ATTEMPT [EVENT [BRANCH]]: the attempt ATTEMPT of the run 7 of $COMMIT ended without passing; the run's
# conclusion is $CONCLUSION, or failure.
ended() {
  REPO=owner/repo RUN_ID=7 RUN_ATTEMPT=$1 RUN_EVENT=${2:-push} RUN_BRANCH=${3-main} RUN_COMMIT=$COMMIT \
    RUN_URL=$RUN RUN_CONCLUSION=${CONCLUSION:-failure} USKN_CI_GH="$W/bin/gh" sh "$ROOT/scripts/ci-after-run.sh"
}

# calls PATTERN: print how many calls of gh match PATTERN.
calls() {
  grep -c -- "$1" "$W/log" || true
}

failure_on_main_is_reported() {
  world
  echo '11 failure verify (macos-15)' >"$W/jobs"
  ended 2
  # It asks about the attempt that ended, not about one that may have started since.
  test "$(calls '^api repos/owner/repo/actions/runs/7/attempts/2/jobs')" = 1
  test "$(calls '^issue create ')" = 1
  test "$(cat "$W/title")" = "$TITLE"
  grep -F 'verify (macos-15)' "$W/body" | grep -qF failure
  grep -qF "$COMMIT" "$W/body"
  grep -qF "$RUN/attempts/2" "$W/body"
  # A job that failed is not started again: it would fail again.
  test "$(calls 'rerun-failed-jobs')" = 0
}

unassigned_starts_again() {
  world
  echo '11 cancelled verify (macos-15)' >"$W/jobs"
  echo 11 >"$W/unassigned"
  for attempt in 1 2 3; do
    ended "$attempt"
  done
  test "$(calls '^api -X POST repos/owner/repo/actions/runs/7/rerun-failed-jobs')" = 3
  test "$(calls '^issue ')" = 0
}

still_unassigned_is_reported() {
  world
  echo '11 cancelled verify (macos-15)' >"$W/jobs"
  echo 11 >"$W/unassigned"
  ended 4
  test "$(calls 'rerun-failed-jobs')" = 0
  test "$(calls '^issue create ')" = 1
  grep -F 'verify (macos-15)' "$W/body" | grep -qF "$UNASSIGNED"
}

real_failure_is_not_started_again() {
  world
  printf '%s\n' '11 cancelled verify (macos-15)' '12 failure verify (ubuntu-24.04)' >"$W/jobs"
  echo 11 >"$W/unassigned"
  ended 1
  test "$(calls 'rerun-failed-jobs')" = 0
  # Both jobs are in the issue, each with what happened to it.
  grep -F 'verify (macos-15)' "$W/body" | grep -qF "$UNASSIGNED"
  grep -F 'verify (ubuntu-24.04)' "$W/body" | grep -qF failure
}

only_main_is_reported() {
  world
  echo '11 failure verify (ubuntu-24.04)' >"$W/jobs"
  # A pull request, even from a branch named main, and a push to another branch.
  ended 1 pull_request main
  ended 1 push v2
  test "$(calls '^issue ')" = 0
  # A job of such a run that no runner took is still started again, whatever the branch is called.
  echo 11 >"$W/unassigned"
  ended 1 pull_request topic
  ended 1 pull_request ''
  test "$(calls 'rerun-failed-jobs')" = 2
  ended 4 pull_request topic
  test "$(calls '^issue ')" = 0
}

later_attempt_is_added() {
  world
  echo '11 failure verify (macos-15)' >"$W/jobs"
  printf '%s\n' '3 ほかのissue' "12 $TITLE" >"$W/issues"
  # A person started the run again, and it did not pass again.
  ended 5
  test "$(calls '^issue create ')" = 0
  test "$(calls '^issue comment 12 ')" = 1
  grep -F 'verify (macos-15)' "$W/comment" | grep -qF failure
  grep -qF "$RUN/attempts/5" "$W/comment"
  # An issue of another commit does not stand for this one.
  echo '12 mainのCIが通らなかった：fffffff' >"$W/issues"
  ended 6
  test "$(calls '^issue create ')" = 1
}

no_job_is_reported() {
  world
  # A run that started no job, as when GitHub does not accept the workflow file.
  CONCLUSION=startup_failure ended 1
  test "$(calls 'rerun-failed-jobs')" = 0
  test "$(calls '^issue create ')" = 1
  grep -qF startup_failure "$W/body"
  # Of a pull request, it is not reported.
  CONCLUSION=startup_failure ended 1 pull_request topic
  test "$(calls '^issue create ')" = 1
}

unknown_is_reported() {
  # Whether a runner took the job is not known: the run is not started again, and it is reported.
  world
  echo '11 cancelled verify (macos-15)' >"$W/jobs"
  echo 11 >"$W/unassigned"
  : >"$W/fail/annotations"
  ended 1
  test "$(calls 'rerun-failed-jobs')" = 0
  grep -F 'verify (macos-15)' "$W/body" | grep -qF cancelled
  # The run could not be started again.
  world
  echo '11 cancelled verify (macos-15)' >"$W/jobs"
  echo 11 >"$W/unassigned"
  : >"$W/fail/rerun"
  ended 1
  grep -F 'verify (macos-15)' "$W/body" | grep -qF "$UNASSIGNED"
  # The jobs could not be read.
  world
  : >"$W/fail/jobs"
  ended 1
  test "$(calls '^issue create ')" = 1
  # The open issues could not be listed: a second issue for a commit is better than none.
  world
  echo '11 failure verify (macos-15)' >"$W/jobs"
  echo "12 $TITLE" >"$W/issues"
  : >"$W/fail/list"
  ended 1
  test "$(calls '^issue create ')" = 1
}

workflow_starts_the_script() {
  # It follows every run of verify that ended, and runs the script of the default branch: the checkout names no
  # other commit, so a pull request cannot put its own script there.
  grep -qx '    workflows: \[verify\]' "$WORKFLOW"
  grep -qx '    types: \[completed\]' "$WORKFLOW"
  grep -qx '        run: sh scripts/ci-after-run.sh' "$WORKFLOW"
  fails grep -q 'ref:' "$WORKFLOW"
  # What the script may do: start a run again, and open an issue.
  grep -qx '  actions: write' "$WORKFLOW"
  grep -qx '  issues: write' "$WORKFLOW"
  # The run reaches the script as variables, never as text of the command.
  for v in RUN_ID RUN_ATTEMPT RUN_EVENT RUN_BRANCH RUN_COMMIT RUN_URL RUN_CONCLUSION; do
    grep -q "^          $v: \${{ github.event.workflow_run\.[a-z_]* }}\$" "$WORKFLOW"
  done
  fails grep -q 'run:.*[$]{{' "$WORKFLOW"
}

it "mainへのpushの後のCIでジョブが落ちたとき、落ちたジョブと実行の記録の場所を書いたissueを1件出す" failure_on_main_is_reported
it "CIの実行で、通らなかったジョブがどれもランナーが付かずに取り消されたものであるとき、その実行を3回まで再実行し、issueは出さない" unassigned_starts_again
it "mainへのpushの後のCIで、3回再実行してもランナーが付かないとき、検査されなかったことをissueに出す" still_unassigned_is_reported
it "CIの実行に、ほかの理由で落ちたジョブがあるときは、その実行を再実行しない" real_failure_is_not_started_again
it "CIが通らなかったことのissueは、mainへのpushの後の実行だけに出し、PRとほかのブランチの実行には出さない" only_main_is_reported
it "同じコミットのissueが開いているあいだは、issueを重ねて出さず、後の実行も通らなかったことをそのissueに書き足す" later_attempt_is_added
it "mainへのpushの後のCIが、ジョブを1つも始めずに終わったとき、issueを出す" no_job_is_reported
it "GitHubから実行の様子を読めないときと、再実行を始められないときも、mainへのpushの後のCIが通らなかったことをissueに出す" unknown_is_reported
it "verify の実行が終わるたびに、ワークフローが、既定のブランチにある後始末のスクリプトを実行する" workflow_starts_the_script
finish
