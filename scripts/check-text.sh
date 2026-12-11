#!/bin/sh
# Check this repository's Japanese documents with textlint, under the rules of the Japanese writing skill.
# Usage: check-text.sh [README.md] [docs-dir]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
readme=${1:-README.md}
docs=${2:-docs}
command -v textlint >/dev/null 2>&1 || { echo "check-text: textlint is missing; run make setup"; exit 1; }
# Paths without spaces: find prints one per line, and the shell splits them.
# shellcheck disable=SC2046
textlint --config "$here/../plugin/skills/japanese-writing/textlintrc.json" "$readme" $(find "$docs" -type f -name '*.md' | sort)
