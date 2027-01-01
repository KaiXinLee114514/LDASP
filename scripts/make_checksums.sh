#!/bin/bash
# Generate SHA256SUMS and MD5SUMS for a directory of release artifacts.
#
# Usage: ./scripts/make_checksums.sh [DIR]
#   DIR default: $HOME/lkandroid/release
#
# Both lists use the standard `sha256sum` / `md5sum` text format
# (`<hash>  <filename>`), so they can be verified with:
#   sha256sum -c SHA256SUMS
#   md5sum -c MD5SUMS
set -euo pipefail

DIR="${1:-${RELEASE_DIR:-$HOME/lkandroid/release}}"
if [ ! -d "$DIR" ]; then
    echo "ERROR: directory not found: $DIR" >&2
    exit 1
fi
cd "$DIR"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# All regular files in this directory, excluding the checksum lists themselves.
# NUL-separated so filenames with spaces/odd characters work.
find . -maxdepth 1 -type f \
    ! -name SHA256SUMS ! -name MD5SUMS \
    -printf '%f\0' | LC_ALL=C sort -z > "$TMP/files.z"
if [ ! -s "$TMP/files.z" ]; then
    echo "ERROR: no files to checksum in $DIR" >&2
    exit 1
fi

echo ">>> writing $DIR/SHA256SUMS"
# Temporary output + mv, so a failed run never leaves a half-written list.
xargs -0 sha256sum -- < "$TMP/files.z" > "$TMP/SHA256SUMS"
mv "$TMP/SHA256SUMS" SHA256SUMS

echo ">>> writing $DIR/MD5SUMS"
xargs -0 md5sum -- < "$TMP/files.z" > "$TMP/MD5SUMS"
mv "$TMP/MD5SUMS" MD5SUMS

echo ">>> files:"
tr '\0' '\n' < "$TMP/files.z" | sed 's/^/    /'
echo ">>> done:"
ls -l SHA256SUMS MD5SUMS
echo "Verify with: cd '$DIR' && sha256sum -c SHA256SUMS && md5sum -c MD5SUMS"
