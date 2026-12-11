#!/bin/sh
# Fail when a document uses a name the glossary chose to avoid (README「文章の検査」).
# The glossary is a YAML list of entries, each with `term:` and `avoid: [alias, ...]` on its own lines.
# Usage: check-glossary.sh GLOSSARY FILE...
set -eu
glossary=$1
shift
pairs=$(awk '
  /^[ \t]*-?[ \t]*term:/ { sub(/^[ \t]*-?[ \t]*term:[ \t]*/, ""); term = $0; next }
  /^[ \t]*avoid:/ {
    sub(/^[ \t]*avoid:[ \t]*\[/, ""); sub(/\][ \t]*$/, "")
    n = split($0, a, ",")
    for (i = 1; i <= n; i++) { gsub(/^[ \t]+|[ \t]+$/, "", a[i]); if (a[i] != "") print a[i] "\t" term }
  }
' "$glossary")
status=0
tab=$(printf '\t')
while IFS=$tab read -r alias term; do
  [ -n "$alias" ] || continue
  for f in "$@"; do
    if grep -nF -- "$alias" "$f" >/dev/null; then
      grep -nF -- "$alias" "$f" | sed "s|^|check-glossary: $f:|; s|\$| ($alias: use $term)|"
      status=1
    fi
  done
done <<EOT
$pairs
EOT
exit "$status"
