#!/bin/sh
# Edge cases of moving the pins of external plugins and of checking the names their text gives
# (README「外部のスキルとプラグイン」). Nothing reaches the network.
# The tests write Markdown with backticks, so backticks inside single quotes are meant literally.
# shellcheck disable=SC2016
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

UPDATE="$ROOT/scripts/update-plugins.sh"

# repo DIR PATH: a repository whose PATH holds a plugin, with two commits; print the first commit, then the second.
repo() {
  git init -q "$1"
  git -C "$1" config user.email test@example.invalid
  git -C "$1" config user.name test
  git -C "$1" config commit.gpgsign false
  mkdir -p "$1/$2/.claude-plugin"
  echo '{ "name": "p" }' >"$1/$2/.claude-plugin/plugin.json"
  git -C "$1" add -A
  git -C "$1" commit -q -m one
  git -C "$1" rev-parse HEAD
  echo '{ "name": "p", "description": "two" }' >"$1/$2/.claude-plugin/plugin.json"
  git -C "$1" commit -q -am two
  git -C "$1" rev-parse HEAD
}

prose_names_nothing() {
  d=$(scratch)
  mkdir -p "$d/s"
  printf '%s\n' 'After npm install completes, use npx to open the app.' 'Run `npx real-tool` now.' \
    '```sh' 'pip install fenced-pkg' '```' 'And pip install prose words here.' >"$d/s/SKILL.md"
  sh "$ROOT/scripts/check-names.sh" --list "$d/s" >"$d/out"
  printf '%s\n' "npm real-tool" "pypi fenced-pkg" | diff - "$d/out"
}

moves_only_its_entry() {
  d=$(scratch)
  # b is in the first commit beside a, and no later commit changes its folder: both are pinned at that commit.
  mkdir -p "$d/up/plugins/b"
  echo '{ "name": "b" }' >"$d/up/plugins/b/plugin.json"
  repo "$d/up" plugins/a >"$d/shas"
  old=$(sed -n 1p "$d/shas")
  new=$(sed -n 2p "$d/shas")
  printf '%s\n' "# kind name ref checksum checked platform url" \
    "trial a $old - 2026-12-01 - file://$d/up#plugins/a" \
    "trial b $old - 2026-12-01 - file://$d/up#plugins/b" >"$d/versions.txt"
  cat >"$d/marketplace.json" <<JSON
{
  "name": "m",
  "owner": { "name": "t" },
  "plugins": [
    { "name": "a", "source": { "source": "git-subdir", "url": "file://$d/up", "path": "plugins/a", "sha": "$old" } },
    { "name": "b", "source": { "source": "git-subdir", "url": "file://$d/up", "path": "plugins/b", "sha": "$old" } }
  ]
}
JSON
  sh "$UPDATE" "$d/versions.txt" "$d/marketplace.json" >"$d/out" 2>&1 || { cat "$d/out"; return 1; }
  grep '"name": "a"' "$d/marketplace.json" | grep -q "$new"
  grep '"name": "b"' "$d/marketplace.json" | grep -q "$old"
}

moves_root_plugin() {
  d=$(scratch)
  repo "$d/up" . >"$d/shas"
  old=$(sed -n 1p "$d/shas")
  new=$(sed -n 2p "$d/shas")
  printf '%s\n' "# kind name ref checksum checked platform url" "trial p $old - 2026-12-01 - file://$d/up" >"$d/versions.txt"
  cat >"$d/marketplace.json" <<JSON
{
  "name": "m",
  "owner": { "name": "t" },
  "plugins": [ { "name": "p", "source": { "source": "url", "url": "file://$d/up", "sha": "$old" } } ]
}
JSON
  sh "$UPDATE" "$d/versions.txt" "$d/marketplace.json" >"$d/out" 2>&1 || { cat "$d/out"; return 1; }
  grep -q "\"sha\": \"$new\"" "$d/marketplace.json"
}

# A domain whose top name has no address (as githubusercontent.com) still exists when it has name servers.
domain_with_name_servers() {
  d=$(scratch)
  mkdir -p "$d/s" "$d/bin" "$d/web"
  printf '%s\n' 'See https://raw.registered.dev/x and https://gone.dev/y.' >"$d/s/SKILL.md"
  printf '%s\n' '#!/bin/sh' 'case "$*" in *registered.dev*) echo ns1.provider.net. ;; esac' >"$d/bin/dig"
  chmod +x "$d/bin/dig"
  PATH="$d/bin:$PATH" USKN_NAMES_WEB="file://$d/web/" sh "$ROOT/scripts/check-names.sh" "$d/s" >"$d/out" || true
  test "$(cat "$d/out")" = "missing domain gone.dev"
}

it "名前の検査は、コードの範囲と囲みの外の文章からは、パッケージの名前を拾わない" prose_names_nothing
it "update-plugins は、同じコミットに固定した別の項目のmarketplaceの固定を動かさない" moves_only_its_entry
it "update-plugins は、リポジトリの根にあるプラグインの固定も動かす" moves_root_plugin
it "名前の検査は、名前の引けないドメインでも、ネームサーバーを持てば、有るとみなす" domain_with_name_servers
finish
