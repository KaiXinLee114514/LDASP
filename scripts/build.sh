#!/bin/bash
# Build LKAndroid (lk_sagit-userdebug).
#
# Usage: ./scripts/build.sh [SRC_DIR] [JOBS]
#   SRC_DIR default ~/lkandroid/los20
#   JOBS    default 8
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
SRC="${1:-$HOME/lkandroid/los20}"
JOBS="${2:-8}"

cd "$SRC"
if [ ! -f build/envsetup.sh ]; then
    echo "ERROR: $SRC is not an Android source tree" >&2
    exit 1
fi
if [ ! -d vendor/lkandroid ]; then
    echo ">>> installing vendor/lkandroid"
    mkdir -p vendor
    cp -a "$ROOT/vendor/lkandroid" vendor/lkandroid
fi
if [ ! -s vendor/lkandroid/linux/lklinux.tar.gz ]; then
    echo "WARNING: vendor/lkandroid/linux/lklinux.tar.gz missing — run build_linuxroot.sh first" >&2
fi
if [ ! -s vendor/lkandroid/etc/lkandroid/Magisk-v31.1.apk ]; then
    echo "WARNING: Magisk APK missing — run fetch_magisk.sh first" >&2
fi

# shellcheck disable=SC1091
source build/envsetup.sh
lunch "lk_sagit-userdebug"
# LineageOS envsetup only sets LINEAGE_BUILD for products named lineage_*;
# our product is lk_sagit, so export it explicitly to enable vendor/lineage config.
export LINEAGE_BUILD=sagit
echo ">>> building with -j$JOBS ($(date +%H:%M:%S))"
m -j"$JOBS" 2>&1 | tee -a "$HOME/lkandroid/build.log"
echo ">>> build done ($(date +%H:%M:%S))"
ls -lh out/target/product/sagit/*.zip out/target/product/sagit/boot.img 2>/dev/null || true

# ---- assemble release dir + checksum lists ---------------------------------
REL="${RELEASE_DIR:-$HOME/lkandroid/release}"
mkdir -p "$REL"
cp -f out/target/product/sagit/lineage-*.zip "$REL/" 2>/dev/null || true
if [ -f out/target/product/sagit/boot.img ]; then
    if [ -f "$HOME/lkandroid/magisk_patch/magiskboot" ]; then
        echo ">>> patching boot.img with Magisk -> $REL/magisk-boot.img"
        "$HERE/patch_boot_magisk.sh" out/target/product/sagit/boot.img "$REL/magisk-boot.img"
    else
        echo "WARNING: Magisk payload missing; run scripts/fetch_magisk.sh to patch boot" >&2
        cp -f out/target/product/sagit/boot.img "$REL/boot.img" 2>/dev/null || true
    fi
fi
if [ -s "$REL"/*.zip ] 2>/dev/null || ls "$REL" >/dev/null 2>&1; then
    echo ">>> generating SHA256SUMS / MD5SUMS in $REL"
    "$HERE/make_checksums.sh" "$REL"
fi
echo ">>> release artifacts in $REL"
