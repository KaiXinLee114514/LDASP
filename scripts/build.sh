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
echo ">>> building with -j$JOBS ($(date +%H:%M:%S))"
m -j"$JOBS" 2>&1 | tee -a "$HOME/lkandroid/build.log"
echo ">>> build done ($(date +%H:%M:%S))"
ls -lh out/target/product/sagit/*.zip out/target/product/sagit/boot.img 2>/dev/null || true
