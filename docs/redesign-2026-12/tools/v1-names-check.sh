#!/bin/bash
# v1-names-check.sh <dir>: report names of v1 parts in the v2 spec set under <dir>.
# Prints "<file>:<line>: <name>" per finding. Exit 0 clean, 1 findings, 2 usage.
set -u
[ $# -eq 1 ] && [ -d "$1" ] || { echo "usage: v1-names-check.sh <dir>" >&2; exit 2; }
dir=$1
list="$(cd "$(dirname "$0")" && pwd)/v1-names.txt"
found=0
while IFS= read -r name; do
  case "$name" in ''|'#'*) continue ;; esac
  # ASCII names match as whole words; Japanese names match anywhere.
  if printf '%s' "$name" | LC_ALL=C grep -q '[^ -~]'; then
    pat=$name
  else
    pat="(^|[^A-Za-z0-9_-])${name}([^A-Za-z0-9_-]|\$)"
  fi
  out=$(cd "$dir" && grep -rniE --include='*.md' --include='*.yml' --include='*.yaml' --include='*.txt' \
        -e "$pat" . 2>/dev/null | sed -E 's|^\./||; s|^([^:]+:[0-9]+):.*|\1|')
  [ -n "$out" ] || continue
  found=1
  printf '%s\n' "$out" | while IFS= read -r loc; do echo "$loc: $name"; done
done < "$list"
exit $found
