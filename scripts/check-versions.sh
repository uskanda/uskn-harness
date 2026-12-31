#!/bin/sh
# INV-04: every entry of the version list is pinned by a 40-character SHA or by a version with a sha256 checksum,
# and carries the date it was last checked; every `uses:` in the CI workflows is an entry of the list; and the
# marketplace's external plugins are the list's `plugin`, `optional`, and `trial` entries, pinned at the same commit.
# Usage: check-versions.sh [versions.txt] [workflows-dir] [marketplace.json]
# The marketplace defaults to .claude-plugin/marketplace.json beside the version list.
# Line format: kind name ref checksum checked platform url ("-" for an empty field).
set -eu
list=${1:-versions.txt}
workflows=${2:-.github/workflows}
market=${3:-$(dirname "$list")/.claude-plugin/marketplace.json}
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/plugins-lib.sh
. "$here/plugins-lib.sh"
status=0

awk '
  /^[ \t]*(#|$)/ { next }
  {
    if (NF != 7) { printf "check-versions: line %d needs 7 fields, has %d\n", NR, NF; bad = 1; next }
    ref = $3; sum = $4; date = $5
    sha = (ref ~ /^[0-9a-f]+$/ && length(ref) == 40)
    checksum = (sum ~ /^[0-9a-f]+$/ && length(sum) == 64)
    if (!sha && !checksum) { printf "check-versions: line %d (%s) has neither a 40-character SHA nor a checksum\n", NR, $2; bad = 1 }
    if (date !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) { printf "check-versions: line %d (%s) has no checked date\n", NR, $2; bad = 1; next }
    m = substr(date, 6, 2) + 0; d = substr(date, 9, 2) + 0
    if (m < 1 || m > 12 || d < 1 || d > 31) { printf "check-versions: line %d (%s) has an invalid date %s\n", NR, $2, date; bad = 1 }
  }
  END { exit bad }
' "$list" || status=1

tmp=$(mktemp "${TMPDIR:-/tmp}/uskn-versions.XXXXXX")
trap 'rm -f "$tmp" "$tmp.market"' EXIT INT TERM
pinned=$(awk '$1 == "action" { print $2 "@" $3 }' "$list")
for f in "$workflows"/*.yml "$workflows"/*.yaml; do
  [ -e "$f" ] || continue
  sed -n 's/^[[:space:]]*-\{0,1\}[[:space:]]*uses:[[:space:]]*\([^[:space:]#]*\).*/\1/p' "$f" >"$tmp"
  while read -r use; do
    case $use in ./*) continue ;; esac
    printf '%s\n' "$pinned" | grep -qx "$use" || {
      echo "check-versions: $f uses $use, which is not pinned in $list"
      status=1
    }
  done <"$tmp"
done

if [ -f "$market" ]; then
  awk '$1 == "plugin" || $1 == "optional" || $1 == "trial" { print $2, $3 }' "$list" | sort >"$tmp"
  # From a file: inside the macOS sandbox, diff cannot read a pipe.
  market_plugins "$market" | sort >"$tmp.market"
  diff "$tmp" "$tmp.market" >/dev/null || {
    echo "check-versions: the external plugins of $market differ from the plugin, optional, and trial entries of $list:"
    diff "$tmp" "$tmp.market" | sed -n 's/^[<>] /  /p'
    status=1
  }
elif grep -Eq '^(plugin|optional|trial) ' "$list"; then
  echo "check-versions: $list pins plugins, but $market is missing"
  status=1
fi
exit "$status"
