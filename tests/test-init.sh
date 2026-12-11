#!/bin/sh
# INV-06, INV-10, INV-11 and `uskn-harness init` and `uskn-harness doctor`: what a product repository gets, and
# what is reported when it drifts.
# The fixtures write shell scripts, so `$` inside single quotes is meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

H="$ROOT/bin/uskn-harness"
# The five checks a product repository can copy, by the files that make each of them.
CHECK_FILES="harness-lib.sh check-invariants.sh check-invariant-change.sh check-change.sh record-outcome.sh
behaviors.sh check-decisions.sh check-plans.sh"

# product DIR: a product repository with the three required things, on branch `feature` off `main`.
product() {
  git init -q -b main "$1"
  git -C "$1" config user.email test@example.invalid
  git -C "$1" config user.name test
  git -C "$1" config commit.gpgsign false
  mkdir -p "$1/tests"
  printf '%s\n' '# product' '## Hard constraints' '- INV-01: rule.' '## Tests' >"$1/AGENTS.md"
  echo '# product' >"$1/README.md"
  printf 'verify:\n\tsh tests/test-a.sh\n' >"$1/Makefile"
  printf '%s\n' 'it() { shift; "$@"; }' 'it "INV-01：x" true' >"$1/tests/test-a.sh"
  git -C "$1" add -A
  git -C "$1" commit -q -m 最初
  git -C "$1" checkout -q -b feature
}

# A HOME and an empty version list of the case's own.
setup_env() {
  W=$(scratch)
  mkdir -p "$W/home"
  : >"$W/versions.txt"
}

hx() {
  HOME="$W/home" USKN_HARNESS_VERSIONS="$W/versions.txt" sh "$H" "$@"
}

# in REPO COMMAND...: run a harness command inside REPO.
in_repo() {
  _r=$1
  shift
  (cd "$_r" && hx "$@")
}

all_answers() {
  echo --unattended "$1" --protected "$2" --checks "$3"
}

doctor_quiet_when_complete() {
  setup_env
  r=$(scratch)/p
  product "$r"
  hx install >/dev/null
  in_repo "$r" doctor >"$W/out"
  test ! -s "$W/out"
}

doctor_names_missing() {
  setup_env
  hx install >/dev/null
  for missing in AGENTS.md README.md verify; do
    r=$(scratch)/p
    product "$r"
    case $missing in
      verify) printf 'build:\n\ttrue\n' >"$r/Makefile" ;;
      *) rm "$r/$missing" ;;
    esac
    fails in_repo "$r" doctor >"$W/out"
    grep -q "$missing" "$W/out" || { echo "doctor did not name $missing"; cat "$W/out"; return 1; }
  done
}

init_places_only_chosen() {
  setup_env
  r=$(scratch)/p
  product "$r"
  # shellcheck disable=SC2046
  in_repo "$r" init $(all_answers no no no) >/dev/null
  test -z "$(git -C "$r" status --porcelain --untracked-files=all)"
  test -z "$(git -C "$r" config core.hooksPath || true)"
}

init_lists_before_writing() {
  setup_env
  r=$(scratch)/p
  product "$r"
  # shellcheck disable=SC2046
  in_repo "$r" init $(all_answers yes yes no) >"$W/out"
  l=$(grep -n '\.githooks/pre-push' "$W/out" | head -n 1 | cut -d: -f1)
  w=$(grep -n '^placed: ' "$W/out" | head -n 1 | cut -d: -f1)
  test -n "$l"
  test -n "$w"
  test "$l" -lt "$w"
  cmp "$r/.githooks/pre-push" "$ROOT/templates/product/.githooks/pre-push"
}

init_keeps_existing() {
  setup_env
  r=$(scratch)/p
  product "$r"
  mkdir -p "$r/.claude"
  echo '{"mine": true}' >"$r/.claude/settings.json"
  # shellcheck disable=SC2046
  in_repo "$r" init $(all_answers yes no no) >"$W/out"
  test "$(cat "$r/.claude/settings.json")" = '{"mine": true}'
  # The rest is still placed.
  test -f "$r/.githooks/pre-push"
  test -f "$r/.claude/hooks/block-main-push.sh"
}

init_no_unattended_no_hooks() {
  setup_env
  r=$(scratch)/p
  product "$r"
  # shellcheck disable=SC2046
  in_repo "$r" init $(all_answers no no yes) >/dev/null
  test ! -e "$r/.githooks"
  test ! -e "$r/.claude"
}

init_checks_and_make_lines() {
  setup_env
  r=$(scratch)/p
  product "$r"
  # shellcheck disable=SC2046
  in_repo "$r" init $(all_answers no no yes) >"$W/out"
  for f in $CHECK_FILES; do
    cmp "$r/scripts/harness/$f" "$ROOT/scripts/$f"
  done
  for c in check-invariants check-invariant-change check-change check-plans; do
    grep -q "^$c:" "$W/out" || { echo "no make line for $c"; return 1; }
  done
}

init_enables_hook() {
  setup_env
  r=$(scratch)/p
  product "$r"
  # shellcheck disable=SC2046
  in_repo "$r" init $(all_answers yes yes no) >/dev/null
  test "$(git -C "$r" config core.hooksPath)" = .githooks
}

# initialized REPO: a product repository that took every option, with the hook enabled and the user layer installed.
initialized() {
  product "$1"
  hx install >/dev/null
  # shellcheck disable=SC2046
  in_repo "$1" init $(all_answers yes yes yes) >/dev/null
}

doctor_stale_hook() {
  setup_env
  r=$(scratch)/p
  initialized "$r"
  in_repo "$r" doctor >/dev/null
  echo '# local change' >>"$r/.githooks/pre-push"
  fails in_repo "$r" doctor >"$W/out"
  grep -q '\.githooks/pre-push' "$W/out"
}

doctor_stale_check() {
  setup_env
  r=$(scratch)/p
  initialized "$r"
  echo '# local change' >>"$r/scripts/harness/check-plans.sh"
  fails in_repo "$r" doctor >"$W/out"
  grep -q 'check-plans.sh' "$W/out"
  fails grep -q 'check-change.sh' "$W/out"
}

doctor_hook_not_enabled() {
  setup_env
  r=$(scratch)/p
  initialized "$r"
  git -C "$r" config --unset core.hooksPath
  fails in_repo "$r" doctor >"$W/out"
  grep -q 'pre-push' "$W/out"
}

doctor_user_layer_drift() {
  setup_env
  r=$(scratch)/p
  initialized "$r"
  echo '{}' >"$W/home/.claude/settings.json"
  fails in_repo "$r" doctor >"$W/out"
  grep -q 'settings.json' "$W/out"
}

doctor_silent_ok() {
  setup_env
  r=$(scratch)/p
  initialized "$r"
  in_repo "$r" doctor >"$W/out" 2>&1
  test ! -s "$W/out"
}

sample_passes_empty_home() {
  setup_env
  r=$(scratch)/p
  product "$r"
  # shellcheck disable=SC2046
  in_repo "$r" init $(all_answers no no yes) >"$W/out"
  # Add the printed lines to the Makefile, as a person would, and commit the change with its test.
  sed -n '/^# Add to the Makefile/,$p' "$W/out" | sed '1d' >>"$r/Makefile"
  grep -q '^verify:' "$r/Makefile"
  printf '%s\n' 'it() { shift; "$@"; }' 'it "INV-01：y" true' >"$r/tests/test-b.sh"
  git -C "$r" add -A
  git -C "$r" commit -q -m 検査を置く -m 'Test-Exempt: config: 検査の写しを置くだけ'
  e=$(scratch)
  (cd "$r" && unset XDG_CONFIG_HOME CLAUDE_CONFIG_DIR && HOME="$e" make verify)
}

it "INV-06：doctor は、必須の3つがそろった製品リポジトリで、不足を知らせない" doctor_quiet_when_complete
it "INV-06：doctor は、必須の3つのどれかが欠けた製品リポジトリで、欠けたものの名前を挙げて失敗する" doctor_names_missing
it "INV-06：init は、必須の3つのほかのファイルを、答えで選ばれたときだけ置く" init_places_only_chosen
it "INV-10：検査の写しを置いた見本のリポジトリの検査は、ユーザー層が空の環境で通る" sample_passes_empty_home
it "INV-11：init は、書く前に、置くものの一覧を出力する" init_lists_before_writing
it "INV-11：init は、既にあるファイルを上書きしない" init_keeps_existing
it "init は、無人の実行を使わないと答えたリポジトリに、hookと設定のひな形を置かない" init_no_unattended_no_hooks
it "init は、検査を使うと答えたリポジトリに5つの検査の写しを置き、make verify に足す行を出力する" init_checks_and_make_lines
it "init は、そのcloneでpre-pushのhookを有効にする" init_enables_hook
it "doctor は、配ったひな形と違うpre-pushのhookを、古いものとして名前を挙げる" doctor_stale_hook
it "doctor は、配った検査の写しが古いとき、その名前を挙げる" doctor_stale_check
it "doctor は、pre-pushのhookがそのcloneで有効になっていないとき、そのことを知らせる" doctor_hook_not_enabled
it "doctor は、ユーザー層の設定が今の版の install の置くものと違うとき、そのことを知らせる" doctor_user_layer_drift
it "doctor は、何も問題が無いとき、終了コード0を返して何も書かない" doctor_silent_ok
finish
