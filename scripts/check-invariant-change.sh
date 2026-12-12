#!/bin/sh
# Every commit of the change that edits the Hard constraints section of AGENTS.md carries `Invariant-Change: INV-xx`,
# naming each invariant it adds, changes, or removes.
# Usage: check-invariant-change.sh [repo-dir]
set -eu
# A hook's environment names the hook's repository (GIT_DIR and its relatives); drop it, so git looks at the paths given.
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
root=$(cd "${1:-.}" && git rev-parse --show-toplevel)
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/harness-lib.sh
. "$here/harness-lib.sh"

base=$(base_commit)
if [ -z "$base" ]; then
  if [ "$(conf mode report)" = enforce ] && base_expected; then
    echo "check-invariant-change: the integration branch $(conf base_branch main) is not in this clone, so nothing was compared; fetch it (git fetch origin $(conf base_branch main))"
    exit 1
  fi
  echo "check-invariant-change: no integration branch to compare with; nothing was compared"
  exit 0
fi

# section COMMIT: print the Hard constraints section of AGENTS.md at COMMIT.
section() {
  git -C "$root" show "$1:AGENTS.md" 2>/dev/null |
    awk '/^## / { inside = ($0 ~ /^## Hard constraints[[:space:]]*$/); next } inside'
}

work=$(mktemp -d "${TMPDIR:-/tmp}/uskn-invchange.XXXXXX")
trap 'rm -rf "$work"' EXIT INT TERM
status=0
for c in $(git -C "$root" rev-list --no-merges "$base..HEAD"); do
  if git -C "$root" rev-parse --verify --quiet "$c^" >/dev/null; then
    section "$c^" >"$work/old"
  else
    : >"$work/old"
  fi
  section "$c" >"$work/new"
  cmp -s "$work/old" "$work/new" && continue
  named=$(trailers "$c^!" Invariant-Change | grep -o 'INV-[0-9][0-9]*' | sort -u || true)
  short=$(git -C "$root" rev-parse --short "$c")
  if [ -z "$named" ]; then
    echo "check-invariant-change: $short changes the Hard constraints section without an Invariant-Change: line"
    status=1
    continue
  fi
  # The lines that differ, as invariant numbers.
  changed=$(sort "$work/old" >"$work/o"; sort "$work/new" >"$work/n"; comm -3 "$work/o" "$work/n" |
    sed -n 's/^[[:space:]]*- \(INV-[0-9][0-9]*\):.*/\1/p' | sort -u)
  for n in $changed; do
    printf '%s\n' "$named" | grep -qx "$n" || {
      echo "check-invariant-change: $short changes $n, which its Invariant-Change: line does not name"
      status=1
    }
  done
done
exit "$status"
