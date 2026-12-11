#!/bin/sh
# Install the tools of the version list for this platform into <dest>/bin, and nothing else.
# Each download is checked against its sha256 before it is unpacked.
# Usage: setup.sh [versions.txt] [dest]
set -eu
list=${1:-versions.txt}
dest=${2:-.tools}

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

work=$(mktemp -d "${TMPDIR:-/tmp}/uskn-setup.XXXXXX")
trap 'rm -rf "$work"' EXIT INT TERM
mkdir -p "$work/bin"

awk -v p="$platform" '$1 == "tool" && $6 == p { print $2, $3, $4, $7 }' "$list" >"$work/tools"
while read -r name version sum url; do
  archive="$work/$name.archive"
  curl -fsSL -o "$archive" "$url"
  actual=$(sha256 "$archive")
  if [ "$actual" != "$sum" ]; then
    echo "setup: checksum mismatch for $name $version: expected $sum, got $actual" >&2
    exit 1
  fi
  mkdir -p "$work/unpack/$name"
  tar -xf "$archive" -C "$work/unpack/$name"
  bin=$(find "$work/unpack/$name" -type f -name "$name" | head -n 1)
  if [ -z "$bin" ]; then
    echo "setup: $name not found in its archive" >&2
    exit 1
  fi
  cp "$bin" "$work/bin/$name"
  chmod +x "$work/bin/$name"
  echo "setup: $name $version"
done <"$work/tools"

# Replace the whole bin directory, so a tool that left the list does not stay installed.
rm -rf "${dest:?}/bin"
mkdir -p "$dest"
mv "$work/bin" "$dest/bin"
