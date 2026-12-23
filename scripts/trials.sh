#!/bin/sh
# The trials (README「お試しの部品」): external plugins the owner installs by hand, each with a deadline in the
# retirement condition of its row in docs/parts.md (`期限 YYYY-MM-DD`). Once a deadline has passed, the daily loop
# opens an issue that asks whether to keep or remove the trial, and points to the issue where that is decided.
# Usage: trials.sh expired [PARTS]   print `part deadline` for each trial whose deadline has passed
#        trials.sh notify COMMIT     open one issue for the trials past their deadline at COMMIT, unless the same
#                                    list was reported before
#   USKN_LOOP_TODAY, USKN_LOOP_GH, USKN_LOOP_REPO, USKN_LOOP_ROOT, USKN_LOOP_STATE: as for loop.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/loop-lib.sh
. "$here/loop-lib.sh"
today=${USKN_LOOP_TODAY:-$(date -u +%Y-%m-%d)}
gh=${USKN_LOOP_GH:-gh}
# The issue where the owner decides, at the end of the trials, which of them leave the marketplace.
DECISION_ISSUE=70

expired() {
  LC_ALL=C awk -F '|' -v today="$today" '
    function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    /^\| *`/ {
      if (!match($5, /期限 [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) next
      due = substr($5, RSTART + RLENGTH - 10, 10)
      part = trim($2); gsub(/`/, "", part)
      if (today > due) print part, due
    }
  ' "${1:-$root/docs/parts.md}"
}

notify() {
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/uskn-trials.XXXXXX")
  git -C "$root" show "$1:docs/parts.md" >"$tmp/parts.md"
  expired "$tmp/parts.md" >"$tmp/expired"
  if [ ! -s "$tmp/expired" ] || cmp -s "$tmp/expired" "$state/loop/trials-reported"; then
    rm -rf "$tmp"
    return 0
  fi
  if [ -n "${USKN_LOOP_REPO:-}" ]; then
    slug=$USKN_LOOP_REPO
  else
    slug=$(git -C "$root" remote get-url origin | sed -n 's|.*github\.com[:/]\(.*\)$|\1|p' | sed 's|\.git$||')
  fi
  {
    echo "次のお試しは、\`docs/parts.md\` の期限を過ぎた（部品、期限）。"
    echo
    sed 's/^/- /' "$tmp/expired"
    echo
    echo "それぞれ、残すか外すかを決める。決めた結果は https://github.com/$slug/issues/$DECISION_ISSUE の表に書く。"
    echo "残すなら、台帳の行を部品の行に書き直す。外すなら、marketplace、\`versions.txt\`、台帳、手引きから消す。"
  } >"$tmp/body"
  "$gh" issue create --repo "$slug" --title "お試しの期限：$(awk '{ printf "%s%s", sep, $1; sep = "、" }' "$tmp/expired")" \
    --body-file "$tmp/body" >&2
  state_dir
  mkdir -p "$state/loop"
  cp "$tmp/expired" "$state/loop/trials-reported"
  rm -rf "$tmp"
}

case ${1:-} in
  expired) shift; expired "$@" ;;
  notify) [ $# -eq 2 ] || { sed -n '5,7p' "$0" | sed 's/^# //' >&2; exit 2; }; notify "$2" ;;
  *) sed -n '5,7p' "$0" | sed 's/^# //' >&2; exit 2 ;;
esac
