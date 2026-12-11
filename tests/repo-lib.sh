# shellcheck shell=sh
# Helpers for tests that build small git repositories under $TMPDIR. Source after lib.sh.

# new_repo DIR [CONF-LINES...]: a repository on `main` holding src/calc.sh (prints 1), tests/test-calc.sh (expects 1),
# README.md, and harness.conf made of the given lines; everything committed once.
new_repo() {
  _d=$1
  shift
  git init -q -b main "$_d"
  git -C "$_d" config user.email test@example.invalid
  git -C "$_d" config user.name test
  git -C "$_d" config commit.gpgsign false
  mkdir -p "$_d/src" "$_d/tests"
  echo 'echo 1' >"$_d/src/calc.sh"
  expect "$_d" 1
  echo '# product' >"$_d/README.md"
  printf '%s\n' "$@" >"$_d/harness.conf"
  commit "$_d" "最初のコミット"
}

# The settings most tests use.
CONF="base_branch = main
mode = report
tests = tests/*
docs = *.md
test_command = sh"

# conf_repo DIR: new_repo with $CONF, then a branch `feature` to work on.
conf_repo() {
  _old_ifs=$IFS
  IFS='
'
  # shellcheck disable=SC2086
  new_repo "$1" $CONF
  IFS=$_old_ifs
  git -C "$1" checkout -q -b feature
}

# expect DIR VALUE: make tests/test-calc.sh expect src/calc.sh to print VALUE.
expect() {
  printf '%s\n' "test \"\$(sh src/calc.sh)\" = $2" >"$1/tests/test-calc.sh"
}

# calc DIR VALUE: make src/calc.sh print VALUE.
calc() {
  printf 'echo %s\n' "$2" >"$1/src/calc.sh"
}

# commit DIR MESSAGE [MORE-PARAGRAPHS...]: commit everything; each extra argument is a paragraph (trailers last).
commit() {
  _d=$1
  shift
  _msg=$1
  shift
  for _p in "$@"; do
    _msg=$(printf '%s\n\n%s' "$_msg" "$_p")
  done
  git -C "$_d" add -A
  git -C "$_d" commit -q --no-verify -m "$_msg"
}

# run_check DIR: run the change check on DIR; output in DIR.out, outcomes in DIR.log, status in DIR.status.
run_check() {
  if OUTCOMES_LOG="$1.log" sh "$ROOT/scripts/check-change.sh" "$1" >"$1.out" 2>&1; then
    echo 0 >"$1.status"
  else
    echo 1 >"$1.status"
  fi
  cat "$1.out"
}

# has DIR TEXT: the check's output has a line starting with TEXT.
has() {
  grep -q "^$2" "$1.out"
}

# no_findings DIR: the check ran and reported no finding.
no_findings() {
  grep -q '^check-change: ' "$1.out" || { echo "the check did not run"; return 1; }
  if grep -q '^finding' "$1.out"; then
    echo "unexpected finding"
    return 1
  fi
}
