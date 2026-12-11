#!/bin/sh
# INV-04 and INV-05: the version list and `make setup`.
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

it "INV-04：版の一覧の各項目が、40桁のSHAか、版とチェックサムを持つ" entries_pinned
it "INV-04：版の一覧の各項目が、確かめた日付を持つ" entries_dated
it "INV-04：CIの設定が使う外部の部品が、すべて版の一覧にある" ci_parts_listed
it "INV-05：make setup が、版の一覧にある道具だけを入れる" setup_installs_only_listed
finish
