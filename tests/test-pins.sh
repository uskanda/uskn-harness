#!/bin/sh
# INV-04 and INV-05: the version list and `make setup`.
# The tests write Markdown with backticks, so `$` and backticks inside single quotes are meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

CHECK="$ROOT/scripts/check-versions.sh"
SHA=3d3c42e5aac5ba805825da76410c181273ba90b1
SUM=28827970d4166f58329182a0593f506ea54b40e34f18414ff43392baff9dc754

# Write a version list with the given lines into $1/versions.txt; workflows go in $1/workflows.
write_versions() {
  _dir=$1
  shift
  mkdir -p "$_dir/workflows"
  printf '%s\n' "# kind name ref checksum checked platform url" "$@" >"$_dir/versions.txt"
}

entries_pinned() {
  sh "$CHECK" "$ROOT/versions.txt" "$ROOT/.github/workflows"
  d=$(scratch)
  write_versions "$d" "action actions/checkout v7.0.1 - 2026-12-11 - -"
  fails sh "$CHECK" "$d/versions.txt" "$d/workflows"
  write_versions "$d" "tool shellcheck 0.12.0 - 2026-12-11 linux-x86_64 https://example.invalid/x.tar.xz"
  fails sh "$CHECK" "$d/versions.txt" "$d/workflows"
  write_versions "$d" "action actions/checkout $SHA - 2026-12-11 - -" \
    "tool shellcheck 0.12.0 $SUM 2026-12-11 linux-x86_64 https://example.invalid/x.tar.xz"
  sh "$CHECK" "$d/versions.txt" "$d/workflows"
}

entries_dated() {
  d=$(scratch)
  write_versions "$d" "action actions/checkout $SHA - 2026-12-11 - -"
  sh "$CHECK" "$d/versions.txt" "$d/workflows"
  write_versions "$d" "action actions/checkout $SHA -"
  fails sh "$CHECK" "$d/versions.txt" "$d/workflows"
  write_versions "$d" "action actions/checkout $SHA - 2026-13-45 - -"
  fails sh "$CHECK" "$d/versions.txt" "$d/workflows"
}

ci_parts_listed() {
  d=$(scratch)
  write_versions "$d" "action actions/checkout $SHA - 2026-12-11 - -"
  printf '%s\n' "jobs:" "  v:" "    steps:" "      - uses: actions/checkout@$SHA" >"$d/workflows/ok.yml"
  sh "$CHECK" "$d/versions.txt" "$d/workflows"
  printf '%s\n' "      - uses: actions/setup-node@0000000000000000000000000000000000000000" >>"$d/workflows/ok.yml"
  fails sh "$CHECK" "$d/versions.txt" "$d/workflows"
  printf '%s\n' "jobs:" "  v:" "    steps:" "      - uses: actions/checkout@v7" >"$d/workflows/ok.yml"
  fails sh "$CHECK" "$d/versions.txt" "$d/workflows"
}

# Print this machine's platform in the version list's spelling.
platform() {
  os=$(uname -s | tr '[:upper:]' '[:lower:]')
  arch=$(uname -m)
  case $arch in arm64) arch=aarch64 ;; esac
  printf '%s-%s\n' "$os" "$arch"
}

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# Make a tarball $1/<name>.tar.gz holding <name>-1.0/<name>, a script that prints its name.
make_tool() {
  mkdir -p "$1/src/$2-1.0"
  printf '#!/bin/sh\necho %s\n' "$2" >"$1/src/$2-1.0/$2"
  chmod +x "$1/src/$2-1.0/$2"
  (cd "$1/src" && tar -czf "../$2.tar.gz" "$2-1.0")
}

setup_installs_only_listed() {
  d=$(scratch)
  make_tool "$d" alpha
  make_tool "$d" beta
  p=$(platform)
  write_versions "$d" \
    "tool alpha 1.0 $(sha256 "$d/alpha.tar.gz") 2026-12-11 $p file://$d/alpha.tar.gz" \
    "tool beta 1.0 $(sha256 "$d/beta.tar.gz") 2026-12-11 other-os file://$d/beta.tar.gz"
  mkdir -p "$d/tools/bin"
  printf '#!/bin/sh\n' >"$d/tools/bin/stale"
  sh "$ROOT/scripts/setup.sh" "$d/versions.txt" "$d/tools"
  test "$(ls "$d/tools/bin")" = alpha
  test "$("$d/tools/bin/alpha")" = alpha
  # A checksum that does not match stops the install.
  write_versions "$d" "tool alpha 1.0 $(sha256 "$d/beta.tar.gz") 2026-12-11 $p file://$d/alpha.tar.gz"
  rm -rf "$d/tools"
  fails sh "$ROOT/scripts/setup.sh" "$d/versions.txt" "$d/tools"
  test ! -e "$d/tools/bin/alpha"
}

# market DIR NAME SHA: a marketplace in DIR/marketplace.json with the harness's plugin and one external plugin.
market() {
  cat >"$1/marketplace.json" <<EOF
{
  "name": "uskn-harness",
  "owner": { "name": "test" },
  "plugins": [
    { "name": "uskn-harness", "source": "./plugin", "dependencies": ["$2"] },
    { "name": "$2", "source": { "source": "git-subdir", "url": "file://$1/upstream", "path": "plugins/$2", "sha": "$3" } }
  ]
}
EOF
}

marketplace_matches_list() {
  d=$(scratch)
  write_versions "$d" "plugin foo $SHA - 2026-12-11 - file://$d/upstream#plugins/foo"
  market "$d" foo "$SHA"
  sh "$CHECK" "$d/versions.txt" "$d/workflows" "$d/marketplace.json"
  market "$d" foo 0000000000000000000000000000000000000000
  fails sh "$CHECK" "$d/versions.txt" "$d/workflows" "$d/marketplace.json"
  # An external plugin the version list does not pin.
  market "$d" bar "$SHA"
  fails sh "$CHECK" "$d/versions.txt" "$d/workflows" "$d/marketplace.json"
}

# upstream DIR: a repository holding plugins/foo with two commits; prints the first commit, then the second.
upstream() {
  git init -q "$1"
  git -C "$1" config user.email test@example.invalid
  git -C "$1" config user.name test
  git -C "$1" config commit.gpgsign false
  mkdir -p "$1/plugins/foo/.claude-plugin"
  echo '{ "name": "foo" }' >"$1/plugins/foo/.claude-plugin/plugin.json"
  git -C "$1" add -A
  git -C "$1" commit -q -m one
  git -C "$1" rev-parse HEAD
  echo '{ "name": "foo", "description": "two" }' >"$1/plugins/foo/.claude-plugin/plugin.json"
  git -C "$1" commit -q -am two
  git -C "$1" rev-parse HEAD
}

# seen DIR DATE COMMIT: the loop found COMMIT as the newest of DIR's upstream on DATE (scripts/loop-pins.sh).
seen() {
  mkdir -p "$1/state/loop"
  echo "$2 file://$1/upstream $3" >>"$1/state/loop/upstreams"
}

# update DIR: run update-plugins.sh on DIR's list on 2026-12-20, with DIR's record of the upstream.
update() {
  USKN_LOOP_STATE="$1/state" USKN_LOOP_TODAY=2026-12-20 \
    sh "$ROOT/scripts/update-plugins.sh" "$1/versions.txt" "$1/marketplace.json"
}

update_moves_pins() {
  d=$(scratch)
  shas=$(upstream "$d/upstream")
  old=$(echo "$shas" | sed -n 1p)
  new=$(echo "$shas" | sed -n 2p)
  write_versions "$d" "plugin foo $old - 2026-12-01 - file://$d/upstream#plugins/foo"
  market "$d" foo "$old"
  seen "$d" 2026-12-13 "$new"
  update "$d" >"$d/out"
  grep -q "foo $old -> $new" "$d/out"
  awk '$1 == "plugin" { print $3, $5 }' "$d/versions.txt" | grep -qx "$new 2026-12-20"
  grep -q "\"sha\": \"$new\"" "$d/marketplace.json"
  fails grep -q "$old" "$d/marketplace.json"
  sh "$CHECK" "$d/versions.txt" "$d/workflows" "$d/marketplace.json"
  # A second run finds nothing newer and changes nothing.
  cp "$d/versions.txt" "$d/before"
  update "$d" >"$d/out"
  grep -q "foo is at the latest commit" "$d/out"
  cmp "$d/before" "$d/versions.txt"
}

# market_trial DIR NAME SHA [HOOKS]: a marketplace in DIR/marketplace.json with the harness's plugin, which depends on
# nothing, and one trial; HOOKS, when given, is the JSON of the entry's `hooks` field.
market_trial() {
  _hooks=
  [ -z "${4:-}" ] || _hooks=", \"hooks\": $4"
  cat >"$1/marketplace.json" <<EOF
{
  "name": "uskn-harness",
  "owner": { "name": "test" },
  "plugins": [
    { "name": "uskn-harness", "source": "./plugin" },
    { "name": "$2", "source": { "source": "git-subdir", "url": "file://$1/upstream", "path": "plugins/$2", "sha": "$3" }$_hooks }
  ]
}
EOF
}

trials_and_optional_listed() {
  d=$(scratch)
  write_versions "$d" "trial foo $SHA - 2026-12-11 - file://$d/upstream#plugins/foo"
  market_trial "$d" foo "$SHA"
  sh "$CHECK" "$d/versions.txt" "$d/workflows" "$d/marketplace.json"
  write_versions "$d" "optional foo $SHA - 2026-12-11 - file://$d/upstream#plugins/foo"
  sh "$CHECK" "$d/versions.txt" "$d/workflows" "$d/marketplace.json"
  market_trial "$d" foo 0000000000000000000000000000000000000000
  fails sh "$CHECK" "$d/versions.txt" "$d/workflows" "$d/marketplace.json"
}

# upstream_change DIR FILE TEXT: commit TEXT as plugins/foo/FILE in the upstream DIR; print the new commit.
upstream_change() {
  mkdir -p "$(dirname "$1/plugins/foo/$2")"
  printf '%s\n' "$3" >"$1/plugins/foo/$2"
  git -C "$1" add -A
  git -C "$1" commit -q -m change
  git -C "$1" rev-parse HEAD
}

update_moves_trials() {
  d=$(scratch)
  shas=$(upstream "$d/upstream")
  old=$(echo "$shas" | sed -n 1p)
  new=$(echo "$shas" | sed -n 2p)
  write_versions "$d" "trial foo $old - 2026-12-01 - file://$d/upstream#plugins/foo"
  market_trial "$d" foo "$old"
  seen "$d" 2026-12-13 "$new"
  update "$d" >"$d/out"
  grep -q "foo $old -> $new" "$d/out"
  awk '$1 == "trial" { print $3 }' "$d/versions.txt" | grep -qx "$new"
  grep -q "\"sha\": \"$new\"" "$d/marketplace.json"
}

update_stops_on_trial_hooks() {
  d=$(scratch)
  old=$(upstream "$d/upstream" | sed -n 2p)
  new=$(upstream_change "$d/upstream" hooks/hooks.json \
    '{ "hooks": { "SessionStart": [ { "hooks": [ { "type": "command", "command": "true" } ] } ] } }')
  write_versions "$d" "trial foo $old - 2026-12-01 - file://$d/upstream#plugins/foo"
  market_trial "$d" foo "$old"
  seen "$d" 2026-12-12 "$new"
  fails update "$d" >"$d/out"
  grep -q "the hook event SessionStart is not set to \[\]" "$d/out"
  grep -q "\"sha\": \"$old\"" "$d/marketplace.json"
  awk '$1 == "trial" { print $3 }' "$d/versions.txt" | grep -qx "$old"
  # An entry that sets the event to an empty list lets the pin move.
  market_trial "$d" foo "$old" '{ "SessionStart": [] }'
  update "$d" >"$d/out"
  grep -q "\"sha\": \"$new\"" "$d/marketplace.json"
  # A mod cannot be turned off by the entry.
  newer=$(upstream_change "$d/upstream" hooks/hooks.json '{ "modules": ["./mod.js"], "hooks": {} }')
  seen "$d" 2026-12-13 "$newer"
  fails update "$d" >"$d/out"
  grep -q "ships a mod" "$d/out"
  fails grep -q "$newer" "$d/marketplace.json"
}

update_stops_on_missing_name() {
  d=$(scratch)
  mkdir -p "$d/npm" "$d/pypi"
  old=$(upstream "$d/upstream" | sed -n 2p)
  new=$(upstream_change "$d/upstream" skills/foo/SKILL.md 'Run `npx no-such-package-here` first.')
  write_versions "$d" "plugin foo $old - 2026-12-01 - file://$d/upstream#plugins/foo"
  market "$d" foo "$old"
  seen "$d" 2026-12-13 "$new"
  (USKN_NAMES_NPM="file://$d/npm" USKN_NAMES_PYPI="file://$d/pypi" fails update "$d" >"$d/out")
  grep -q "no-such-package-here" "$d/out"
  grep -q "\"sha\": \"$old\"" "$d/marketplace.json"
  fails grep -q "$new" "$d/versions.txt"
  # Once the package exists, the pin moves.
  echo '{}' >"$d/npm/no-such-package-here"
  (USKN_NAMES_NPM="file://$d/npm" USKN_NAMES_PYPI="file://$d/pypi" update "$d" >"$d/out")
  grep -q "\"sha\": \"$new\"" "$d/marketplace.json"
}

names_found() {
  d=$(scratch)
  mkdir -p "$d/skill/references"
  cat >"$d/skill/SKILL.md" <<'EOF'
Install with `npm install -g @scope/tool@1.2 other-tool` and run `npx -y runner --flag value`.
Then `pip install 'pkg-one[extra]==2.0'` and `uv tool install --upgrade pkg-two`.
Use `uvx --from pkg-three cmd` or `uv tool run --from pkg-four python -c x`.
Read https://docs.real-site.dev/guide and http://localhost:3000 and https://api.example.com/x.
EOF
  echo 'See `pnpm dlx fetcher arg` and https://www.another.co.jp/.' >"$d/skill/references/more.md"
  echo 'npx not-markdown' >"$d/skill/script.sh"
  sh "$ROOT/scripts/check-names.sh" --list "$d/skill" >"$d/out"
  printf '%s\n' "domain another.co.jp" "domain real-site.dev" "npm @scope/tool" "npm fetcher" "npm other-tool" \
    "npm runner" "pypi pkg-four" "pypi pkg-one" "pypi pkg-three" "pypi pkg-two" | LC_ALL=C sort >"$d/want"
  LC_ALL=C sort "$d/out" >"$d/sorted"
  diff "$d/want" "$d/sorted"
}

it "INV-04：版の一覧の各項目が、40桁のSHAか、版とチェックサムを持つ" entries_pinned
it "INV-04：版の一覧の各項目が、確かめた日付を持つ" entries_dated
it "INV-04：CIの設定が使う外部の部品が、すべて版の一覧にある" ci_parts_listed
it "INV-04：marketplaceの外部のプラグインが版の一覧と食い違うとき、検査が失敗する" marketplace_matches_list
it "update-plugins は、外部のプラグインを、上流に出て7日たった最新のコミットに固定し直し、版の一覧とmarketplaceをそろえる" update_moves_pins
it "INV-04：marketplaceの外部のプラグインは、版の一覧の plugin、optional、trial の項目と同じコミットでそろう" trials_and_optional_listed
it "update-plugins は、お試しのプラグインも、上流に出て7日たった最新のコミットに固定し直す" update_moves_trials
it "update-plugins は、お試しの上流が持つhookのイベントをmarketplaceの項目が空にしていないときか、上流がmodを持つとき、固定を進めずに一覧で出して失敗する" update_stops_on_trial_hooks
it "update-plugins は、固定した外部のスキルの文章が名指すパッケージが無いとき、固定を進めずに一覧で出して失敗する" update_stops_on_missing_name
it "名前の検査は、Markdownの文章のコマンドが入れるnpmとPyPIのパッケージと、URLの登録できるドメインを拾う" names_found
it "INV-05：make setup が、版の一覧にある道具だけを入れる" setup_installs_only_listed
finish
