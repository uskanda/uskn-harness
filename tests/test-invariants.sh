#!/bin/sh
# INV-01 and INV-02: the instruction file and the map from invariants to tests.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

no_claude_md() {
  cd "$ROOT" || return 1
  test -z "$(git ls-files -- CLAUDE.md '*/CLAUDE.md')"
}

# Write AGENTS.md with invariants numbered by the arguments, into directory $1.
write_agents() {
  _dir=$1
  shift
  {
    echo "## Hard constraints"
    for _n in "$@"; do
      printf -- '- INV-%s: rule %s.\n' "$_n" "$_n"
    done
    echo "## Tests"
  } >"$_dir/AGENTS.md"
}

# Write one test file naming the given numbers, into directory $1/tests.
write_tests() {
  _dir=$1
  shift
  mkdir -p "$_dir/tests"
  for _n in "$@"; do
    printf '%s "INV-%s：x" true\n' it "$_n"
  done >"$_dir/tests/test-x.sh"
}

every_invariant_has_test() {
  sh "$ROOT/scripts/check-invariants.sh" "$ROOT/AGENTS.md" "$ROOT/tests"
  d=$(scratch)
  write_agents "$d" 01 02 03
  write_tests "$d" 01 03
  fails sh "$ROOT/scripts/check-invariants.sh" "$d/AGENTS.md" "$d/tests"
}

every_test_number_names_invariant() {
  d=$(scratch)
  write_agents "$d" 01 02
  write_tests "$d" 01 02
  sh "$ROOT/scripts/check-invariants.sh" "$d/AGENTS.md" "$d/tests"
  write_tests "$d" 01 02 09
  fails sh "$ROOT/scripts/check-invariants.sh" "$d/AGENTS.md" "$d/tests"
}

thirty_one_fail() {
  d=$(scratch)
  nums=$(awk 'BEGIN { for (i = 1; i <= 31; i++) printf "%02d ", i }')
  # shellcheck disable=SC2086
  write_agents "$d" $nums
  # shellcheck disable=SC2086
  write_tests "$d" $nums
  fails sh "$ROOT/scripts/check-invariants.sh" "$d/AGENTS.md" "$d/tests"
  # Thirty is still allowed.
  nums=$(awk 'BEGIN { for (i = 1; i <= 30; i++) printf "%02d ", i }')
  # shellcheck disable=SC2086
  write_agents "$d" $nums
  # shellcheck disable=SC2086
  write_tests "$d" $nums
  sh "$ROOT/scripts/check-invariants.sh" "$d/AGENTS.md" "$d/tests"
}

duplicate_fails() {
  d=$(scratch)
  write_agents "$d" 01 02
  write_tests "$d" 01 02
  sh "$ROOT/scripts/check-invariants.sh" "$d/AGENTS.md" "$d/tests"
  write_agents "$d" 01 02 02
  write_tests "$d" 01 02
  fails sh "$ROOT/scripts/check-invariants.sh" "$d/AGENTS.md" "$d/tests"
}

# A repository whose tests are not sh: the settings file says where the tests are and how a test is declared.
other_language() {
  d=$(scratch)/r
  git init -q "$d"
  mkdir -p "$d/spec/unit"
  write_agents "$d" 01 02
  printf '%s\n' 'tests = spec/*' 'test_name = ^[[:space:]]*test\("(.*)",.*$' >"$d/harness.conf"
  printf '%s\n' 'test("INV-01: adds", () => {})' >"$d/spec/unit/add.test.js"
  printf '%s\n' 'test("INV-02: subtracts", () => {})' >"$d/spec/sub.test.js"
  (cd "$d" && sh "$ROOT/scripts/check-invariants.sh" AGENTS.md tests)
  # A number in a comment is not a test carrying it.
  printf '%s\n' '// INV-02 is checked elsewhere' 'test("subtracts", () => {})' >"$d/spec/sub.test.js"
  fails sh -c 'cd "$1" && sh "$2/scripts/check-invariants.sh" AGENTS.md tests' x "$d" "$ROOT" >"$d.out"
  grep -q 'INV-02 has no test' "$d.out"
  # A number no invariant has is found in these tests too.
  printf '%s\n' 'test("INV-02: subtracts", () => {})' 'test("INV-09: x", () => {})' >"$d/spec/sub.test.js"
  fails sh -c 'cd "$1" && sh "$2/scripts/check-invariants.sh" AGENTS.md tests' x "$d" "$ROOT" >"$d.out"
  grep -q 'INV-09' "$d.out"
}

it "INV-01：CLAUDE.md を追跡していない" no_claude_md
it "INV-02：AGENTS.md の不変条件はどれも、その番号を名前かタグに持つテストを持つ" every_invariant_has_test
it "INV-02：テストの持つ番号は、どれも AGENTS.md にある不変条件を指す" every_test_number_names_invariant
it "INV-02：不変条件が31項目あるとき、検査が失敗する" thirty_one_fail
it "INV-02：不変条件の番号が重複しているとき、検査が失敗する" duplicate_fails
it "INV-02：不変条件とテストの対応の検査は、設定が宣言したテストのファイルと名前の書き方で番号を集める" other_language
finish
