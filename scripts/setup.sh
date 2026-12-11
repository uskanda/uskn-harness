#!/bin/sh
# Install the tools of the version list for this platform into <dest>, and nothing else.
#   tool, user-tool  a download checked against its sha256. An archive holding <top>/bin/<name> is kept whole under
#                    <dest>/pkg/<name>, with every file of its bin/ linked from <dest>/bin; otherwise the one file
#                    named <name> is copied to <dest>/bin.
#   npm, user-npm    a lockfile directory of this repository (the url field), checked against its sha256 and
#                    installed with `npm ci`; the lockfile pins every package by its integrity hash.
# Scope `all` (the default, for `make setup`) installs every kind; scope `user` (for `uskn-harness install`)
# installs only the user-* kinds. A run whose entries match the last one changes nothing.
# With --dry-run, print what would be installed and install nothing.
# Usage: setup.sh [versions.txt] [dest] [all|user] [--dry-run]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/.." && pwd)
list=${1:-versions.txt}
dest=${2:-.tools}
scope=${3:-all}
dry=${4:-}

os=$(uname -s | tr '[:upper:]' '[:lower:]')
arch=$(uname -m)
case $arch in arm64) arch=aarch64 ;; esac
platform="$os-$arch"

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

case $scope in
  all) kinds='tool user-tool npm user-npm' ;;
  user) kinds='user-tool user-npm' ;;
  *) echo "setup: unknown scope $scope" >&2; exit 2 ;;
esac

work=$(mktemp -d "${TMPDIR:-/tmp}/uskn-setup.XXXXXX")
trap 'rm -rf "$work"' EXIT INT TERM

# The entries for this platform and scope, tools before npm sets (npm needs node).
awk -v p="$platform" -v kinds=" $kinds " '
  /^[ \t]*(#|$)/ { next }
  index(kinds, " " $1 " ") == 0 { next }
  ($1 ~ /tool$/ && $6 == p) { print 1, $0; next }
  ($1 ~ /npm$/) { print 2, $0 }
' "$list" | sort -s -k1,1 | cut -d' ' -f2- >"$work/entries"

# Nothing to change when the entries are those of the last run.
if [ -f "$dest/stamp" ] && cmp -s "$work/entries" "$dest/stamp"; then
  exit 0
fi
if [ "$dry" = --dry-run ]; then
  while read -r kind name version _rest; do
    echo "setup: would install $name $version ($kind)"
  done <"$work/entries"
  exit 0
fi

mkdir -p "$work/new/bin" "$work/new/pkg"
new="$work/new"
PATH="$new/bin:$PATH"
# npm keeps its cache and notices in the scratch directory, not in the person's HOME.
npm_config_cache="$work/npm-cache"
npm_config_update_notifier=false
export PATH npm_config_cache npm_config_update_notifier

while read -r kind name version sum _checked _platform url; do
  case $kind in
    *tool)
      archive="$work/$name.archive"
      curl -fsSL -o "$archive" "$url"
      actual=$(sha256 "$archive")
      if [ "$actual" != "$sum" ]; then
        echo "setup: checksum mismatch for $name $version: expected $sum, got $actual" >&2
        exit 1
      fi
      mkdir -p "$work/unpack/$name"
      tar -xf "$archive" -C "$work/unpack/$name"
      tree=$(find "$work/unpack/$name" -path "*/bin/$name" -type f | head -n 1)
      if [ -n "$tree" ]; then
        top=$(dirname "$(dirname "$tree")")
        mv "$top" "$new/pkg/$name"
        for f in "$new/pkg/$name"/bin/*; do
          ln -s "../pkg/$name/bin/$(basename "$f")" "$new/bin/$(basename "$f")"
        done
      else
        bin=$(find "$work/unpack/$name" -type f -name "$name" | head -n 1)
        if [ -z "$bin" ]; then
          echo "setup: $name not found in its archive" >&2
          exit 1
        fi
        cp "$bin" "$new/bin/$name"
        chmod +x "$new/bin/$name"
      fi
      ;;
    *npm)
      lock="$repo/$url/package-lock.json"
      actual=$(sha256 "$lock")
      if [ "$actual" != "$sum" ]; then
        echo "setup: checksum mismatch for the lockfile of $name: expected $sum, got $actual" >&2
        exit 1
      fi
      mkdir -p "$new/pkg/$name"
      cp "$repo/$url/package.json" "$lock" "$new/pkg/$name/"
      (cd "$new/pkg/$name" && npm ci --no-audit --no-fund --loglevel=error >/dev/null)
      ln -s "../pkg/$name/node_modules/.bin/$name" "$new/bin/$name"
      ;;
  esac
  echo "setup: $name $version"
done <"$work/entries"

cp "$work/entries" "$new/stamp"
# Replace the whole set, so a tool that left the list does not stay installed.
mkdir -p "$dest"
rm -rf "${dest:?}/bin" "${dest:?}/pkg" "${dest:?}/stamp"
mv "$new/bin" "$new/pkg" "$new/stamp" "$dest/"
