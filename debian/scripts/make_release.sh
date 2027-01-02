#!/bin/bash
# Assemble the LDASP Debian release directory (boot/system/vendor images + checksums).
set -euo pipefail
BASE="${LDASP_DEBIAN_DIR:-/home/kai/ldasp-debian}"
LOS="${LOS20_DIR:-/home/kai/lkandroid/los20}"
REL_ROOT="${LDASP_RELEASE_ROOT:-/home/kai/lkandroid/release}"
STAMP="$(date +%Y%m%d)"
OUT="$REL_ROOT/ldasp-debian-$STAMP-sagit"

mkdir -p "$OUT"
cp -f "$BASE/out/boot-debian.img" "$OUT/boot-debian.img"
cp -f "$BASE/out/system.img" "$OUT/system-debian.img"
cp -f "$LOS/out/target/product/sagit/vendor.img" "$OUT/vendor.img"
cp -f "$0" "$OUT/make_release.sh" 2>/dev/null || true

( cd "$OUT" && sha256sum boot-debian.img system-debian.img vendor.img > SHA256SUMS \
              && md5sum boot-debian.img system-debian.img vendor.img > MD5SUMS )

ls -lh "$OUT"
echo "RELEASE_DIR=$OUT"
