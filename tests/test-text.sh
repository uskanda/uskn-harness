#!/bin/sh
# INV-10 for the tests themselves, and the checks of this repository's Japanese documents.
# The probe is a shell script written out, so `$` inside single quotes is meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

GLOSSARY="$ROOT/docs/glossary.yml"

empty_home() {
  d=$(scratch)
  mkdir -p "$d/tests"
  # The probe passes only when HOME is an empty directory other than the one the runner was given.
  printf '%s\n' '#!/bin/sh' 'set -eu' 'test "$HOME" != "$OUTER_HOME"' 'test -d "$HOME"' \
    'test -z "$(ls -A "$HOME")"' >"$d/tests/test-probe.sh"
  h=$(scratch)
  echo x >"$h/.probe"
  OUTER_HOME=$h HOME=$h sh "$ROOT/scripts/run-tests.sh" "$d/tests"
}

glossary_aliases_fail() {
  test -f "$GLOSSARY"
  sh "$ROOT/scripts/check-glossary.sh" "$GLOSSARY" "$ROOT/README.md"
  d=$(scratch)
  printf '%s\n' '- term: 所有者' '  avoid: [オーナー, 持ち主さん]' '- term: 製品リポジトリ' '  avoid: [プロダクトリポジトリ]' >"$d/g.yml"
  echo '所有者が承認する。' >"$d/ok.md"
  sh "$ROOT/scripts/check-glossary.sh" "$d/g.yml" "$d/ok.md"
  echo 'プロダクトリポジトリに置く。' >"$d/bad.md"
  fails sh "$ROOT/scripts/check-glossary.sh" "$d/g.yml" "$d/ok.md" "$d/bad.md" >"$d/out"
  grep -q 'プロダクトリポジトリ' "$d/out"
  echo '持ち主さんが決める。' >"$d/bad2.md"
  fails sh "$ROOT/scripts/check-glossary.sh" "$d/g.yml" "$d/bad2.md"
}

verify_runs_textlint() {
  # make verify runs the text check, and the check runs textlint with the Japanese writing skill's settings.
  (cd "$ROOT" && make -n verify) | grep -q 'check-text.sh'
  command -v textlint >/dev/null 2>&1 || { echo "textlint is missing; run make setup"; return 1; }
  d=$(scratch)
  mkdir -p "$d/docs"
  printf '%s\n' '# 文書' '' 'これは正しい文である。' >"$d/README.md"
  sh "$ROOT/scripts/check-text.sh" "$d/README.md" "$d/docs"
  printf '%s\n' '# 文書' '' 'これは文である。' '' 'これは文です。' '' 'これも文です。' >"$d/docs/mixed.md"
  fails sh "$ROOT/scripts/check-text.sh" "$d/README.md" "$d/docs"
}

it "INV-10：テストはどれも、ユーザー層が空の環境（空の HOME）で実行される" empty_home
it "用語集が避けると決めた別名が文書にあるとき、検査が失敗する" glossary_aliases_fail
it "make verify が、日本語の文書をtextlintで検査する" verify_runs_textlint
finish
