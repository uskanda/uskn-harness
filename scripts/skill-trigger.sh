#!/bin/sh
# Whether the skills are started (README「スキルが呼ばれるかの試験」): run the plugin's eval cases, plugin/evals/,
# with `claude plugin eval` on the plugin of COMMIT, and print one list item per case.
# Each case is a request a person might type, graded only by whether the transcript holds the Skill call:
# a `-call-` case passes when the skill was started, a `-skip-` case (its grader has `max: 0`) when it was not.
# Every case runs once, without the no-plugin arm, and the report stays local: by default the command would
# publish it to claude.ai.
# Usage: skill-trigger.sh COMMIT
# Exit status: 0 when every case passed, 1 when one failed, 3 when the cases, or some of them, did not run.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/loop-lib.sh
. "$here/loop-lib.sh"
# shellcheck source=tests/json-lib.sh
. "$here/../tests/json-lib.sh"

[ $# -eq 1 ] || { echo "usage: skill-trigger.sh COMMIT" >&2; exit 2; }
commit=$(git -C "$root" rev-parse --verify --quiet "$1^{commit}") || { echo "skill-trigger: $1 is not a commit" >&2; exit 2; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/uskn-skill-trigger.XXXXXX")
trap 'rm -rf "$tmp"' EXIT INT TERM
mkdir "$tmp/src"
git -C "$root" archive "$commit" plugin | tar -xf - -C "$tmp/src"
plugin=$tmp/src/plugin
[ -d "$plugin/evals" ] || { echo "- スキルが呼ばれるかの試験の依頼が、\`plugin/evals/\` に無い"; exit 3; }

# The cases run as the evals' agents do: the same effort (CLAUDE_CODE_EFFORT_LEVEL reaches the runs, and comes
# first among the ways to set it) and, when named, the same model. The runs do not load the user layer.
set -- --trust-plugin --runs 1 --ablation none --no-publish --json "$tmp/result.json" \
  --max-cost-usd "${USKN_LOOP_BUDGET:-5}"
if [ -n "${USKN_LOOP_MODEL:-}" ]; then set -- "$@" --model "$USKN_LOOP_MODEL"; fi
status=0
(cd "$plugin" && scrubbed env CLAUDE_CODE_EFFORT_LEVEL="${USKN_LOOP_EFFORT:-medium}" "$claude" plugin eval . "$@") \
  >"$tmp/out" 2>&1 || status=$?
# Exit status 1 is a case below the threshold, which the lines say; any other failure gave no full result.
if [ ! -s "$tmp/result.json" ] || { [ "$status" != 0 ] && [ "$status" != 1 ]; }; then
  echo "- スキルが呼ばれるかの試験は動かなかった（終了コード ${status}）：$(grep -v '^[[:space:]]*$' "$tmp/out" | tail -n 1)"
  exit 3
fi

# A run that ended abnormally, such as on the API's error (the sign-in, the usage limit), scored 0 without being
# graded: it says nothing of the skills, so no case is graded. A suite stopped short (partial) is the same.
json_paths "$tmp/result.json" >"$tmp/paths"
errors=$(sed -n 's/^cases\[\]\.arms\.with\[\]\.error=//p' "$tmp/paths" | grep -v '^null$' || true)
partial=$(sed -n 's/^partialReason=//p' "$tmp/paths" | sed -n 1p)
if [ -n "$errors" ] || grep -qx 'partial=true' "$tmp/paths"; then
  count=$(printf '%s\n' "$errors" | grep -c . || true)
  echo "- スキルが呼ばれるかの試験は測れなかった（誤りで終わった起動 ${count}件${partial:+、途中で止まった理由 ${partial}}）：$(printf '%s\n' "$errors" | sed -n 1p)"
  exit 3
fi

# The cases in the result's order: each case object holds one name and one score, in either order.
LC_ALL=C awk '
  /^cases\[\]\.name=/ { name = substr($0, length("cases[].name=") + 1) }
  /^cases\[\]\.aggregates\.score=/ { score = substr($0, length("cases[].aggregates.score=") + 1) }
  name != "" && score != "" { print name, score; name = ""; score = "" }
' "$tmp/paths" >"$tmp/cases"
[ -s "$tmp/cases" ] || { echo "- スキルが呼ばれるかの試験の結果に、依頼が1件も無い"; exit 3; }

failed=0
# A case the result does not hold, as when the cost limit stopped the runs, did not run.
for d in "$plugin"/evals/*/; do
  [ -f "$d/prompt.md" ] || continue
  name=$(basename "$d")
  if ! grep -q "^$name " "$tmp/cases"; then
    echo "- \`$name\`：結果に無い（実行されなかった）"
    failed=3
  fi
done
while read -r name score; do
  grader=$plugin/evals/$name/graders/skill.md
  passed=no
  if [ "$score" = 1 ] || [ "$score" = 1.0 ]; then passed=yes; fi
  if grep -qx 'max: 0' "$grader" 2>/dev/null; then
    asked=呼ばれてはいけない依頼
    if [ "$passed" = yes ]; then seen=呼ばれなかった; else seen=呼ばれた; fi
  else
    asked=呼ばれるべき依頼
    if [ "$passed" = yes ]; then seen=呼ばれた; else seen=呼ばれなかった; fi
  fi
  if [ "$passed" = yes ]; then verdict=合格; else verdict=不合格; [ "$failed" = 3 ] || failed=1; fi
  echo "- \`$name\`：${asked}で、${seen}（${verdict}）"
done <"$tmp/cases"
exit "$failed"
