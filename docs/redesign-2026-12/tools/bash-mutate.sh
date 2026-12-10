#!/usr/bin/env bash
# bash-mutate.sh <tree> <target, relative to tree> <bats file, relative to tree> [first line] [last line]
# Prototype of line-scoped mutation testing for bash + bats. For each line in range and each operator that
# applies, write one mutant (first match on the line only), run the bats file, and print
#   killed|survived|timeout <line> <operator> <mutated line>
# then a summary. Bash 3.2 and BSD sed compatible. The tree is restored after each mutant.
set -u
tree="$1"; target="$2"; tests="$3"; first="${4:-1}"; last="${5:-999999}"
file="$tree/$target"
orig="$(mktemp "$tree/../bm-orig.XXXXXX")"; cp "$file" "$orig"
trap 'cp "$orig" "$file"; rm -f "$orig"' EXIT

# operator name | sed -E substitution applied to one line (first match)
ops='eq-ne|s/ -eq / -ne /
ne-eq|s/ -ne / -eq /
ge-gt|s/ -ge / -gt /
gt-ge|s/ -gt / -ge /
le-lt|s/ -le / -lt /
lt-le|s/ -lt / -le /
and-or|s/ && / || /
or-and|s/ \|\| / \&\& /
exit0-1|s/exit 0/exit 1/
exit1-0|s/exit 1/exit 0/
ret0-1|s/return 0/return 1/
ret1-0|s/return 1/return 0/
not-drop|s/if ! /if /
streq-ne|s/ = / != /
strne-eq|s/ != / = /
true-false|s/\btrue\b/false/
empty-z|s/ -n / -z /
z-empty|s/ -z / -n /
inc-dec|s/\+\+/--/
echo-drop|s/^([[:space:]]*)echo /\1: echo /
printf-drop|s/^([[:space:]]*)printf /\1: printf /'

killed=0; survived=0; total=0
n=0
while IFS= read -r line || [ -n "$line" ]; do
  n=$((n + 1))
  [ "$n" -lt "$first" ] && continue
  [ "$n" -gt "$last" ] && break
  case "$line" in \#*|'') continue ;; esac
  while IFS='|' read -r name expr; do
    [ -z "$name" ] && continue
    mutated="$(printf '%s\n' "$line" | sed -E "$expr")"
    [ "$mutated" = "$line" ] && continue
    total=$((total + 1))
    awk -v n="$n" -v m="$mutated" 'NR == n { print m; next } { print }' "$orig" > "$file"
    chmod +x "$file"
    if (cd "$tree" && bats "$tests" >/dev/null 2>&1); then
      survived=$((survived + 1)); verdict=survived
    else
      killed=$((killed + 1)); verdict=killed
    fi
    printf '%s %d %s %s\n' "$verdict" "$n" "$name" "$(printf '%s' "$mutated" | sed -E 's/^[[:space:]]+//')"
    cp "$orig" "$file"
  done <<EOF
$ops
EOF
done < "$orig"
echo "summary target=$target mutants=$total killed=$killed survived=$survived"
