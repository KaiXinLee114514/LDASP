#!/bin/bash
# Apply LKAndroid patches to a LineageOS 20 source tree (idempotent).
#
# Usage: ./scripts/apply_patches.sh [SRC_DIR]   (default: ~/lkandroid/los20)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
SRC="${1:-$HOME/lkandroid/los20}"

cd "$SRC"
if [ ! -d device/xiaomi/sagit ]; then
    echo "ERROR: $SRC does not look like a synced sagit tree" >&2
    exit 1
fi

shopt -s nullglob
PATCHES=("$ROOT"/patches/*.patch)
if [ "${#PATCHES[@]}" -eq 0 ]; then
    echo "No patch files found in $ROOT/patches" >&2
    exit 1
fi

for p in "${PATCHES[@]}"; do
    if git apply --check "$p" 2>/dev/null; then
        git apply "$p"
        echo "applied: $(basename "$p")"
    elif git apply --check -R "$p" 2>/dev/null; then
        echo "already applied: $(basename "$p")"
    else
        echo "ERROR: $(basename "$p") does not apply cleanly — inspect manually:" >&2
        echo "  cd $SRC && git apply --check -v $p" >&2
        exit 1
    fi
done

echo ">>> verification"
KDIR="$SRC/kernel/xiaomi/msm8998/arch/arm64/boot/dts/qcom"
if ls "$KDIR"/*.dtsi >/dev/null 2>&1; then
    grep -rn 'mnt_flags' "$KDIR" | grep -E 'ro,|rw,' | head -10 || true
fi
grep -nE 'by-name/(system|cust).*ext4' device/xiaomi/msm8998-common/rootdir/etc/fstab.qcom || true
echo ">>> done"
