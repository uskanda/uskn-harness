#!/bin/sh
# Check that the change's tests catch the change: run them on the tree before the change and on the tree after it,
# in temporary clones, and restore tests loosened after the red commit. The working tree is never written.
# Findings need fixing; notes inform the owner. `report` mode never fails on findings; `enforce` fails on any.
# Usage: check-change.sh [repo-dir]
set -eu
root=$(cd "${1:-.}" && git rev-parse --show-toplevel)
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/harness-lib.sh
. "$here/harness-lib.sh"

NAME=check-change
EXEMPT_KINDS="refactor config generated ui-visual removal spike"

mode=$(conf mode report)
case $mode in
  report | enforce) ;;
  *) echo "$NAME: mode must be report or enforce, not $mode" >&2; exit 2 ;;
esac
tests_pat=$(conf tests 'test/* tests/*')
run_pat=$(conf run_tests "$tests_pat")
docs_pat=$(conf docs '*.md docs/*')
guarded_pat="$HARNESS_CONF $(conf guarded '')"
test_command=$(conf test_command sh)

base=$(base_commit)
if [ -z "$base" ]; then
  echo "$NAME: no integration branch to compare with; nothing to check"
  exit 0
fi
head=$(git -C "$root" rev-parse HEAD)
echo "$NAME: base $base"
if [ "$base" = "$head" ]; then
  echo "$NAME: no committed change"
  exit 0
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/uskn-change.XXXXXX")
trap 'rm -rf "$work"' EXIT INT TERM
: >"$work/findings"
: >"$work/notes"
finding() { printf '%s\t%s\n' "$1" "$2" >>"$work/findings"; }
note() { printf '%s\t%s\n' "$1" "$2" >>"$work/notes"; }

classify() {
  if matches "$1" "$tests_pat"; then echo test
  elif matches "$1" "$docs_pat"; then echo doc
  else echo code
  fi
}

# The change: every path that differs between the base and HEAD.
git -C "$root" diff --name-status --no-renames "$base" "$head" >"$work/diff"
code_changed=no tests_changed=no
: >"$work/tests" ; : >"$work/added-code"
while IFS="$(printf '\t')" read -r status path; do
  kind=$(classify "$path")
  case $kind in
    code)
      code_changed=yes
      [ "$status" = A ] && printf '%s\n' "$path" >>"$work/added-code"
      ;;
    test)
      tests_changed=yes
      [ "$status" != D ] && printf '%s\n' "$path" >>"$work/tests"
      ;;
  esac
  if matches "$path" "$guarded_pat"; then note checker-changed "$path"; fi
done <"$work/diff"

if [ "$code_changed" = no ] && [ "$tests_changed" = no ]; then
  echo "$NAME: documents only; nothing to check"
  exit 0
fi

range="$base..$head"

# Test-Exempt: <kind>: <reason>
exempt=no
trailers "$range" Test-Exempt >"$work/exempts"
while read -r line; do
  kind=${line%%:*}
  reason=${line#*:}
  kind=$(printf '%s' "$kind" | tr -d ' ')
  reason=$(printf '%s' "$reason" | sed 's/^[[:space:]]*//')
  valid=no
  for k in $EXEMPT_KINDS; do [ "$k" = "$kind" ] && valid=yes; done
  if [ "$valid" = yes ] && [ "$line" != "$kind" ] && [ -n "$reason" ]; then
    exempt=yes
    printf '%s\n' "$kind" >>"$work/exempt-kinds"
  else
    finding bad-exempt "$line"
  fi
done <"$work/exempts"

if [ "$code_changed" = yes ] && [ "$tests_changed" = no ] && [ "$exempt" = no ]; then
  finding no-test "the code changed and no test did"
fi

# The red commit: the last commit that changes only tests, before the first commit that changes code.
red=
for c in $(git -C "$root" rev-list --reverse --no-merges "$range"); do
  only_tests=yes any=no has_code=no
  for path in $(git -C "$root" diff-tree --no-commit-id --name-only -r --no-renames "$c"); do
    any=yes
    case $(classify "$path") in
      test) ;;
      code) has_code=yes; only_tests=no ;;
      *) only_tests=no ;;
    esac
  done
  [ "$has_code" = yes ] && break
  [ "$any" = yes ] && [ "$only_tests" = yes ] && red=$c
done

# Tests edited after the red commit by a commit carrying Test-Amend: keep their edited version.
: >"$work/amended"
if [ -n "$red" ]; then
  for c in $(git -C "$root" rev-list --no-merges "$red..$head"); do
    if [ -n "$(trailers "$c^!" Test-Amend)" ]; then
      for path in $(git -C "$root" diff-tree --no-commit-id --name-only -r --no-renames "$c"); do
        [ "$(classify "$path")" = test ] && printf '%s\n' "$path" >>"$work/amended"
      done
    fi
  done
  sort -u "$work/amended" -o "$work/amended"
  while read -r path; do note test-amend "$path"; done <"$work/amended"
elif [ "$code_changed" = yes ]; then
  note no-red-commit "the change has no commit that changes only tests before the code"
fi

# Build the trees in temporary clones. After: HEAD, with the red commit's tests restored.
clone() {
  git clone -q --shared --no-checkout "$root" "$1"
  git -C "$1" -c advice.detachedHead=false checkout -q --detach "$2"
}
clone "$work/after" "$head"
if [ -n "$red" ]; then
  for path in $(git -C "$root" diff-tree --no-commit-id --name-only -r --no-renames "$red"); do
    grep -qxF "$path" "$work/amended" && continue
    git -C "$root" cat-file -e "$red:$path" 2>/dev/null || continue
    git -C "$work/after" checkout -q "$red" -- "$path"
    grep -qxF "$path" "$work/tests" || printf '%s\n' "$path" >>"$work/tests"
  done
fi
# Before: the base, with the change's tests as they stand in the after tree.
clone "$work/before" "$base"
while read -r path; do
  mkdir -p "$work/before/$(dirname "$path")"
  cp "$work/after/$path" "$work/before/$path"
done <"$work/tests"

run_in() {
  (cd "$1" && sh -c "$test_command \"\$1\"" test "$2") >"$work/run.log" 2>&1
}
mentions_added_code() {
  while read -r code; do
    grep -qF "$code" "$1" && return 0
    grep -qF "$(basename "$code")" "$1" && return 0
  done <"$work/added-code"
  return 1
}

while read -r t; do
  matches "$t" "$run_pat" || continue
  if run_in "$work/after" "$t"; then after=pass; else after=fail; fi
  if run_in "$work/before" "$t"; then before=pass; else before=fail; fi
  if [ "$after" = fail ]; then
    finding fails-after "$t"
  elif [ "$before" = pass ]; then
    finding passes-before "$t"
  elif mentions_added_code "$work/after/$t"; then
    note weak-evidence "$t"
  fi
done <"$work/tests"

# Report, record the counts, and decide.
while IFS="$(printf '\t')" read -r kind detail; do echo "finding $kind: $detail"; done <"$work/findings"
while IFS="$(printf '\t')" read -r kind detail; do echo "note $kind: $detail"; done <"$work/notes"
cut -f1 "$work/findings" "$work/notes" | sort | uniq -c | while read -r n kind; do
  sh "$here/record-outcome.sh" "$NAME" "$kind" "$n"
done
if [ -f "$work/exempt-kinds" ]; then
  sort "$work/exempt-kinds" | uniq -c | while read -r n kind; do
    sh "$here/record-outcome.sh" "$NAME" "exempt-$kind" "$n"
  done
fi

findings=$(wc -l <"$work/findings" | tr -d ' ')
echo "$NAME: $findings finding(s), mode $mode"
if [ "$mode" = enforce ] && [ "$findings" -gt 0 ]; then
  exit 1
fi
exit 0
