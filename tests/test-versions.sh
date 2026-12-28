#!/bin/sh
# Finding the newest releases for the version list's other entries, outside the agent (README「固定する版」,
# scripts/find-versions.js). Nothing reaches the network: the upstreams are folders, and npm is a stand-in.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

FIND="$ROOT/scripts/find-versions.js"
TODAY=2026-12-20
CUTOFF=2026-12-13
OLD_SUM=$(printf '%064d' 0)

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# upstreams: print a new folder D: D/github/o/r.git (tags v1.0.0, v1.1.0, v1.2.0, v2.0.0-rc.1, and v1 at v1.1.0; D/tags
# holds `<tag> <commit>`), D/node, D/npm, D/bin/npm (writes a lock file from package.json; D/npm-args: its arguments),
# and D/tree, the working tree whose pins move.
upstreams() {
  d=$(scratch)
  mkdir -p "$d/github/o" "$d/node" "$d/npm/@s" "$d/bin" "$d/tree/tools/main" "$d/tree/.github/workflows"
  git init -q "$d/up"
  git -C "$d/up" config user.email test@example.invalid
  git -C "$d/up" config user.name test
  git -C "$d/up" config commit.gpgsign false
  for t in v1.0.0 v1.1.0 v1.2.0 v2.0.0-rc.1; do
    git -C "$d/up" commit -q --allow-empty -m "$t"
    # One of them an annotated tag: its commit counts, not the tag object.
    if [ "$t" = v1.1.0 ]; then git -C "$d/up" tag -a -m "$t" "$t"; else git -C "$d/up" tag "$t"; fi
    echo "$t $(git -C "$d/up" rev-parse "$t^{commit}")" >>"$d/tags"
  done
  git -C "$d/up" tag v1 'v1.1.0^{commit}'
  git clone -q --bare "$d/up" "$d/github/o/r.git"
  cat >"$d/bin/npm" <<EOF
#!/bin/sh
echo "\$*" >>"$d/npm-args"
sed 's/^/lock: /' package.json >package-lock.json
EOF
  chmod +x "$d/bin/npm"
  echo "$d"
}

tag() { sed -n "s/^$2 //p" "$1/tags"; }

# find_versions D COMMAND [ARGS...]: run the script with its upstreams pointing into D; the report goes to D/out.
find_versions() {
  _d=$1
  shift
  PATH="$_d/bin:$PATH" USKN_VERSIONS_GITHUB="file://$_d/github" USKN_VERSIONS_NODE="file://$_d/node" \
    USKN_VERSIONS_NPM="file://$_d/npm" node "$FIND" "$@" >"$_d/out"
  cat "$_d/out"
}

# move D NAME...: move the pins of the entries NAME in D/tree.
move() {
  _m=$1
  shift
  for _n in "$@"; do grep "^[a-z-]* $_n " "$_m/tree/versions.txt" | awk '{ print $2, $3, $5 }'; done >"$_m/stale"
  find_versions "$_m" move "$_m/tree" "$_m/stale" "$_m/seen" "$TODAY" "$CUTOFF"
}

# An action moves to the newest release whose tag the loop has seen at that commit for seven days.
action_moves_to_seen_release() {
  d=$(upstreams)
  old=$(tag "$d" v1.0.0)
  printf '%s\n' "# kept" "action o/r $old - 2026-09-01 - -" "action o/other $old - 2026-12-01 - -" >"$d/tree/versions.txt"
  printf '%s\n' "      - uses: o/r@$old" "      - uses: o/other@$old" >"$d/tree/.github/workflows/verify.yml"
  # Seen for the first time today: nothing has been out for seven days yet.
  find_versions "$d" seen "$d/tree/versions.txt" "$d/seen" "$TODAY" || true
  move "$d" o/r
  grep -q "^stuck	o/r	" "$d/out"
  grep -q "^action o/r $old - 2026-09-01 " "$d/tree/versions.txt"
  # v1.2.0 was seen five days ago, the others long ago.
  sed "s/^$TODAY /2026-11-01 /; /v1\.2\.0/s/^[^ ]*/2026-12-15/" "$d/seen" >"$d/s" && mv "$d/s" "$d/seen"
  move "$d" o/r
  new=$(tag "$d" v1.1.0)
  grep -q "^moved	o/r	v1.0.0	v1.1.0	2026-11-01" "$d/out"
  grep -qx "action o/r $new - $TODAY - -" "$d/tree/versions.txt"
  grep -qx "      - uses: o/r@$new" "$d/tree/.github/workflows/verify.yml"
  # What is not asked for stays, the comments included.
  grep -qx "# kept" "$d/tree/versions.txt"
  grep -qx "action o/other $old - 2026-12-01 - -" "$d/tree/versions.txt"
  grep -qx "      - uses: o/other@$old" "$d/tree/.github/workflows/verify.yml"
  # Again: it is the newest one that waited, so only the date moves; a pre-release and `v1` are never taken.
  sed "s/$TODAY - -/2026-09-01 - -/" "$d/tree/versions.txt" >"$d/v" && mv "$d/v" "$d/tree/versions.txt"
  move "$d" o/r
  grep -q "^same	o/r	v1.1.0" "$d/out"
  grep -qx "action o/r $new - $TODAY - -" "$d/tree/versions.txt"
}

# An attacker who takes an upstream over can point an old tag at a new commit: the days count again.
moved_tag_waits_again() {
  d=$(upstreams)
  old=$(tag "$d" v1.0.0)
  echo "action o/r $old - 2026-09-01 - -" >"$d/tree/versions.txt"
  find_versions "$d" seen "$d/tree/versions.txt" "$d/seen" 2026-11-01
  # A second look adds nothing.
  cp "$d/seen" "$d/before"
  find_versions "$d" seen "$d/tree/versions.txt" "$d/seen" 2026-11-02
  cmp "$d/before" "$d/seen"
  git -C "$d/github/o/r.git" update-ref refs/tags/v1.2.0 "$(tag "$d" v2.0.0-rc.1)"
  move "$d" o/r
  grep -q "^moved	o/r	v1.0.0	v1.1.0	" "$d/out"
  # The pinned commit is no longer under any release's tag: a person looks at it.
  git -C "$d/github/o/r.git" update-ref refs/tags/v1.1.0 "$(tag "$d" v2.0.0-rc.1)"
  move "$d" o/r
  grep -q "^stuck	o/r	.*タグ" "$d/out"
}

# A tool from GitHub's releases: every platform moves together, with the checksum of what was downloaded.
github_tool_moves() {
  d=$(upstreams)
  base="file://$d/github/o/r.git/releases/download"
  for v in v1.0.0 v1.1.0 v1.2.0; do
    mkdir -p "$d/github/o/r.git/releases/download/$v"
    for p in linux darwin; do
      echo "$v $p" >"$d/github/o/r.git/releases/download/$v/r-$v.$p.tar.xz"
      touch -t 202611010000 "$d/github/o/r.git/releases/download/$v/r-$v.$p.tar.xz"
    done
  done
  printf '%s\n' "tool r 1.0.0 $OLD_SUM 2026-09-01 linux-x86_64 $base/v1.0.0/r-v1.0.0.linux.tar.xz" \
    "tool r 1.0.0 $OLD_SUM 2026-09-01 darwin-aarch64 $base/v1.0.0/r-v1.0.0.darwin.tar.xz" >"$d/tree/versions.txt"
  find_versions "$d" seen "$d/tree/versions.txt" "$d/seen" 2026-11-01
  # A file that was put up again within the days is not taken, and the release before it is.
  touch -t 202612180000 "$d/github/o/r.git/releases/download/v1.2.0/r-v1.2.0.darwin.tar.xz"
  move "$d" r
  cat "$d/tree/versions.txt"
  grep -q "^moved	r	1.0.0	1.1.0	" "$d/out"
  for p in "linux-x86_64 linux" "darwin-aarch64 darwin"; do
    f=releases/download/v1.1.0/r-v1.1.0.${p#* }.tar.xz
    grep -qxF "tool r 1.1.0 $(sha256 "$d/github/o/r.git/$f") $TODAY ${p% *} file://$d/github/o/r.git/$f" "$d/tree/versions.txt"
  done
}

# node: the newest long-term release, or one of the pinned major version, out for seven days, checked against the
# checksums its site gives.
node_moves() {
  d=$(upstreams)
  cat >"$d/node/index.json" <<'EOF'
[{"version":"v27.0.0","date":"2026-11-01","lts":false},
 {"version":"v26.3.0","date":"2026-12-18","lts":"Name"},
 {"version":"v26.2.0","date":"2026-12-01","lts":"Name"},
 {"version":"v26.1.0","date":"2026-10-01","lts":"Name"}]
EOF
  mkdir -p "$d/node/v26.2.0"
  echo node >"$d/node/v26.2.0/node-v26.2.0-linux-x64.tar.xz"
  sum=$(sha256 "$d/node/v26.2.0/node-v26.2.0-linux-x64.tar.xz")
  echo "$sum  node-v26.2.0-linux-x64.tar.xz" >"$d/node/v26.2.0/SHASUMS256.txt"
  line="user-tool node 26.1.0 $OLD_SUM 2026-09-01 linux-x86_64 file://$d/node/v26.1.0/node-v26.1.0-linux-x64.tar.xz"
  echo "$line" >"$d/tree/versions.txt"
  move "$d" node
  grep -q "^moved	node	26.1.0	26.2.0	2026-12-01" "$d/out"
  grep -qxF "user-tool node 26.2.0 $sum $TODAY linux-x86_64 file://$d/node/v26.2.0/node-v26.2.0-linux-x64.tar.xz" "$d/tree/versions.txt"
  # A download that is not what the site's checksums say moves nothing.
  echo "$line" >"$d/tree/versions.txt"
  echo other >"$d/node/v26.2.0/node-v26.2.0-linux-x64.tar.xz"
  move "$d" node
  grep -q "^stuck	node	.*チェックサム" "$d/out"
  grep -qxF "$line" "$d/tree/versions.txt"
}

# An npm set: each package it names moves, and npm writes the lock file from what was out seven days ago.
npm_moves() {
  d=$(upstreams)
  cat >"$d/npm/main" <<'EOF'
{"dist-tags":{"latest":"2.1.0"},"versions":{"1.0.0":{},"2.0.0":{},"2.0.1":{"deprecated":"broken"},"2.1.0":{},"2.2.0":{},"3.0.0-beta.1":{}},
 "time":{"1.0.0":"2026-01-01T00:00:00.000Z","2.0.0":"2026-12-01T00:00:00.000Z","2.0.1":"2026-12-02T00:00:00.000Z",
 "2.1.0":"2026-12-13T01:00:00.000Z","2.2.0":"2026-11-01T00:00:00.000Z","3.0.0-beta.1":"2026-01-01T00:00:00.000Z"}}
EOF
  cat >"$d/npm/@s/rules" <<'EOF'
{"dist-tags":{"latest":"5.0.0"},"versions":{"5.0.0":{}},"time":{"5.0.0":"2026-01-01T00:00:00.000Z"}}
EOF
  printf '%s\n' '{' '  "name": "set",' '  "private": true,' '  "dependencies": {' '    "main": "1.0.0",' \
    '    "@s/rules": "5.0.0"' '  }' '}' >"$d/tree/tools/main/package.json"
  echo old >"$d/tree/tools/main/package-lock.json"
  echo "user-npm main 1.0.0 $OLD_SUM 2026-09-01 - tools/main" >"$d/tree/versions.txt"
  move "$d" main
  # Not 2.0.1 (deprecated), 2.1.0 (six days), 2.2.0 (above `latest`: put out for testers), or the beta.
  grep -q "^moved	main	1.0.0	2.0.0	2026-12-01" "$d/out"
  grep -qx '    "main": "2.0.0",' "$d/tree/tools/main/package.json"
  grep -qx '    "@s/rules": "5.0.0"' "$d/tree/tools/main/package.json"
  grep -qxF "user-npm main 2.0.0 $(sha256 "$d/tree/tools/main/package-lock.json") $TODAY - tools/main" "$d/tree/versions.txt"
  for a in '--package-lock-only' '--ignore-scripts' "--before=$CUTOFF"; do grep -q -- "$a" "$d/npm-args"; done
  # Nothing newer: npm is not run, and only the date moves.
  rm "$d/npm-args"
  sed "s/$TODAY/2026-09-01/" "$d/tree/versions.txt" >"$d/v" && mv "$d/v" "$d/tree/versions.txt"
  move "$d" main
  grep -q "^same	main	2.0.0" "$d/out"
  fails test -e "$d/npm-args"
}

# A pinned release that its upstream took back is not called the newest: a person looks at it.
withdrawn_pin_is_stuck() {
  d=$(upstreams)
  base="file://$d/github/o/r.git/releases/download"
  mkdir -p "$d/tree/tools/gone"
  for s in main gone; do
    printf '%s\n' '{' '  "dependencies": {' "    \"$s\": \"1.1.0\"" '  }' '}' >"$d/tree/tools/$s/package.json"
    echo old >"$d/tree/tools/$s/package-lock.json"
  done
  echo '{"dist-tags":{"latest":"1.0.0"},"versions":{"1.0.0":{},"1.1.0":{"deprecated":"compromised"}},"time":{"1.0.0":"2026-01-01T00:00:00.000Z","1.1.0":"2026-01-02T00:00:00.000Z"}}' >"$d/npm/main"
  echo '{"dist-tags":{"latest":"1.0.0"},"versions":{"1.0.0":{}},"time":{"1.0.0":"2026-01-01T00:00:00.000Z"}}' >"$d/npm/gone"
  echo '[{"version":"v26.0.0","date":"2026-01-01","lts":"Name"}]' >"$d/node/index.json"
  printf '%s\n' "npm main 1.1.0 $OLD_SUM 2026-09-01 - tools/main" "npm gone 1.1.0 $OLD_SUM 2026-09-01 - tools/gone" \
    "user-tool node 26.1.0 $OLD_SUM 2026-09-01 linux-x86_64 file://$d/node/v26.1.0/node-v26.1.0-linux-x64.tar.xz" \
    "tool r 1.3.0 $OLD_SUM 2026-09-01 linux-x86_64 $base/v1.3.0/r-v1.3.0.linux.tar.xz" >"$d/tree/versions.txt"
  cp "$d/tree/versions.txt" "$d/before"
  find_versions "$d" seen "$d/tree/versions.txt" "$d/seen" 2026-11-01
  move "$d" main gone node r
  for n in main gone node r; do grep -q "^stuck	$n	固定している版" "$d/out"; done
  cmp "$d/before" "$d/tree/versions.txt"
}

# An upstream that does not answer stops its own entry alone, and nothing it said is in the report.
unreachable_is_stuck() {
  d=$(upstreams)
  old=$(tag "$d" v1.0.0)
  printf '%s\n' "action o/gone $old - 2026-09-01 - -" "action o/r $old - 2026-09-01 - -" \
    "tool odd 1.0.0 $OLD_SUM 2026-09-01 linux-x86_64 https://example.invalid/odd-1.0.0.tar.xz" >"$d/tree/versions.txt"
  find_versions "$d" seen "$d/tree/versions.txt" "$d/seen" 2026-11-01 || true
  move "$d" o/gone o/r odd
  grep -q "^stuck	o/gone	上流" "$d/out"
  grep -q "^moved	o/r	" "$d/out"
  grep -q "^stuck	odd	" "$d/out"
  test "$(wc -l <"$d/out" | tr -d ' ')" = 3
  grep -q "^action o/gone $old - 2026-09-01 " "$d/tree/versions.txt"
}

it "CIの部品は、ループがタグを同じコミットで7日見た最新のリリースへ動き、ワークフローの参照も一緒に動く" action_moves_to_seen_release
it "上流のタグが別のコミットへ付け替えられたとき、その版は7日を数え直す" moved_tag_waits_again
it "GitHubのリリースの道具は、すべての端末の種類で一緒に、取ってきたファイルのチェックサムで動く" github_tool_moves
it "nodeは、出て7日たった長期の版へ、配布元のチェックサムと合うときだけ動く" node_moves
it "npmの道具は、出て7日たった版へ動き、ロックファイルも7日前までのパッケージで作り直す" npm_moves
it "固定している版を上流が取り下げたとき、最新とは扱わず、理由を出して止まる" withdrawn_pin_is_stuck
it "答えない上流は、その項目だけを止め、ほかの項目は動く" unreachable_is_stuck
finish
