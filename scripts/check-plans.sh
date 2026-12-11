#!/bin/sh
# Check the planning folders (README「決定の表」): every folder directly under plans/ or plans/done/ holds a
# decisions.md that passes check-decisions.sh; a plan under plans/done/ is finished, so its references must exist.
# A repository whose AGENTS.md declares its own planning convention is not checked.
# Usage: check-plans.sh [repo-dir]
set -eu
root=$(cd "${1:-.}" && pwd)
here=$(cd "$(dirname "$0")" && pwd)

if [ -f "$root/AGENTS.md" ] && grep -q '^[[:space:]-]*Planning convention:' "$root/AGENTS.md"; then
  echo "check-plans: AGENTS.md declares its own planning convention; nothing to check"
  exit 0
fi
[ -d "$root/plans" ] || exit 0

status=0
check() {
  if [ ! -f "$1/decisions.md" ]; then
    echo "check-plans: ${1#"$root"/} has no decisions.md"
    status=1
  elif ! sh "$here/check-decisions.sh" "$1/decisions.md" "$2" "$root"; then
    status=1
  fi
}
for d in "$root"/plans/*/; do
  [ -d "$d" ] || continue
  d=${d%/}
  [ "$d" = "$root/plans/done" ] && continue
  check "$d" open
done
for d in "$root"/plans/done/*/; do
  [ -d "$d" ] || continue
  check "${d%/}" "done"
done
exit "$status"
