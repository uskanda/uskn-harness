#!/bin/bash
# f2p-proto.sh REPO BASE HEAD WORKDIR : fail-to-pass prototype on archived trees (read-only on REPO).
# Test files: *.bats or under */tests/*. Production: plugins/**, bin/**, Makefile (not tests). bash 3.2 + BSD tools.
set -u
REPO=$1 BASE=$2 HEAD=$3 W=$4
rm -rf "$W"; mkdir -p "$W/b" "$W/h" "$W/t"
git -C "$REPO" archive -o "$W/b.tar" "$BASE" || exit 2
git -C "$REPO" archive -o "$W/h.tar" "$HEAD" || exit 2
git -C "$REPO" diff --no-renames --name-status "$BASE" "$HEAD" > "$W/changes" || exit 2
git -C "$REPO" diff -U0 --no-color "$BASE" "$HEAD" -- '*.bats' > "$W/testpatch" || exit 2
tar -xf "$W/b.tar" -C "$W/b"; tar -xf "$W/h.tar" -C "$W/h"; tar -xf "$W/b.tar" -C "$W/t"
is_test() { case "$1" in openspec/*) return 1 ;; *.bats | */tests/*) return 0 ;; esac; return 1; }
is_prod() { is_test "$1" && return 1; case "$1" in plugins/*/hooks/scripts/* | plugins/*/bin/* | bin/* | Makefile) return 0 ;; esac; return 1; }
PROD=0; TESTS=""
while IFS="$(printf '\t')" read -r st p; do
  [ -n "$p" ] || continue
  if is_test "$p"; then
    case "$st" in
      D) rm -f "$W/t/$p" ;;
      *) mkdir -p "$W/t/$(dirname "$p")"; cp -p "$W/h/$p" "$W/t/$p"
         case "$p" in *.bats) TESTS="$TESTS $p" ;; esac ;;
    esac
  elif is_prod "$p"; then PROD=$((PROD + 1)); fi
done < "$W/changes"
NEW="$(sed -n -E 's/^\+@test "(.*)" \{$/\1/p' "$W/testpatch")"
echo "production files changed: $PROD"; echo "test files run:$TESTS"
[ -n "$TESTS" ] || { echo "verdict: no-test-change"; exit 1; }
start=$(date +%s)
# shellcheck disable=SC2086
( cd "$W/t" && bats --tap $TESTS ) > "$W/t.tap" 2>&1
# shellcheck disable=SC2086
( cd "$W/h" && bats --tap $TESTS ) > "$W/h.tap" 2>&1
end=$(date +%s)
res() { # <tap> -> "status<TAB>name" lines
  sed -n -E 's/^(ok|not ok) [0-9]+ (.*)$/\1	\2/p' "$1" | sed -E 's/ # skip.*$//'
}
res "$W/t.tap" | sort -t "$(printf '\t')" -k2 > "$W/t.res"; res "$W/h.tap" | sort -t "$(printf '\t')" -k2 > "$W/h.res"
f2p=0 xf=0 p2pnew=0
while IFS="$(printf '\t')" read -r hs name; do
  ts="$(awk -F '\t' -v n="$name" '$2==n {print $1; exit}' "$W/t.res")"
  if [ "$hs" != ok ]; then xf=$((xf + 1)); echo "  X->F  $name"; continue; fi
  if [ "$ts" = "not ok" ]; then f2p=$((f2p + 1)); echo "  F->P  $name"
  elif printf '%s\n' "$NEW" | grep -qxF -- "$name"; then p2pnew=$((p2pnew + 1)); echo "  P->P (new test, passes on base)  $name"; fi
done < "$W/h.res"
echo "summary: F->P=$f2p  new-but-already-passing=$p2pnew  failing-on-head=$xf  seconds=$((end - start))"
if [ "$xf" -gt 0 ]; then echo "verdict: fail (tests fail with the full change)"; exit 1; fi
if [ "$PROD" -gt 0 ] && [ "$f2p" -eq 0 ]; then echo "verdict: no-red (production changed, no test fails without it)"; exit 1; fi
echo "verdict: pass"
