#!/bin/bash
# Patch a Mi 6 (sagit) boot.img with Magisk v31.1 entirely on the Linux host.
#
# Uses the x86_64 statically-linked magiskboot extracted from the Magisk APK
# (so no Android device / qemu is needed to repack the boot image).
#
# Usage: ./patch_boot_magisk.sh <stock-boot.img> [out.img]
# Default out.img: <stock-boot.img dir>/magisk-boot.img
set -euo pipefail

BOOT="${1:?usage: $0 <boot.img> [out.img]}"
OUT="${2:-$(dirname "$BOOT")/magisk-boot.img}"
BASE="${MAGISK_PATCH_DIR:-$HOME/lkandroid/magisk_patch}"
WORK="$(mktemp -d /tmp/magisk-patch-XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

cp "$BASE"/{boot_patch.sh,util_functions.sh,magisk,magiskinit,init-ld,magiskboot} "$WORK"/
cd "$WORK"
cp "$BOOT" boot.img
chmod 755 magisk magiskinit magiskboot

# BOOTMODE=true makes the script print progress to stdout (and skip recovery UI).
BOOTMODE=true KEEPVERITY=false KEEPFORCEENCRYPT=false PATCHVBMETAFLAG=false \
    RECOVERYMODE=false LEGACYSAR=false sh boot_patch.sh boot.img

if [ ! -f new-boot.img ]; then
    echo "ERROR: Magisk patch failed (no new-boot.img)" >&2
    exit 1
fi
cp new-boot.img "$OUT"
echo "Patched boot image: $OUT ($(stat -c%s "$OUT") bytes)"
