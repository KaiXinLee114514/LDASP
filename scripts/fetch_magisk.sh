#!/bin/bash
# Download Magisk v31.1 APK and stage the Magisk payload for boot patching.
#
# - APK goes to vendor/lkandroid/etc/lkandroid/Magisk-v31.1.apk (preinstalled on /system)
# - boot_patch payload (magisk/init-ld/magiskinit + x86_64 magiskboot + scripts) goes to
#   ~/lkandroid/magisk_patch for patch_boot_magisk.sh
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
MAGISK_VER="${MAGISK_VER:-v31.1}"
MAGISK_URL="https://github.com/topjohnwu/Magisk/releases/download/${MAGISK_VER}/Magisk-${MAGISK_VER}.apk"
VENDOR_ETC="$ROOT/vendor/lkandroid/etc/lkandroid"
APK="$VENDOR_ETC/Magisk-${MAGISK_VER}.apk"
WORK="${LKANDROID_DIR:-$HOME/lkandroid}"
PATCH_DIR="$WORK/magisk_patch"

mkdir -p "$VENDOR_ETC" "$PATCH_DIR"

if [ -s "$APK" ] && unzip -t "$APK" >/dev/null 2>&1; then
    echo "Magisk APK already present: $APK"
else
    echo ">>> downloading Magisk ${MAGISK_VER} ..."
    rm -f /tmp/magisk.apk
    for proxy in "http://127.0.0.1:7890" ""; do
        if [ -n "$proxy" ]; then
            https_proxy="$proxy" http_proxy="$proxy" ALL_PROXY="socks5://127.0.0.1:7890" \
                curl -fsSL --retry 3 -o /tmp/magisk.apk "$MAGISK_URL" && break
        else
            curl -fsSL --retry 3 -o /tmp/magisk.apk "$MAGISK_URL" && break
        fi
    done
    if ! unzip -t /tmp/magisk.apk >/dev/null 2>&1; then
        echo "ERROR: Magisk download failed or corrupt" >&2
        exit 1
    fi
    cp /tmp/magisk.apk "$APK"
    rm -f /tmp/magisk.apk
fi
echo "APK: $APK ($(stat -c%s "$APK") bytes)"

echo ">>> staging $PATCH_DIR"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
unzip -q "$APK" 'assets/boot_patch.sh' 'assets/util_functions.sh' \
    'lib/arm64-v8a/libmagisk.so' 'lib/arm64-v8a/libmagiskinit.so' \
    'lib/arm64-v8a/libinit-ld.so' 'lib/x86_64/libmagiskboot.so' -d "$TMP"
cp "$TMP/assets/boot_patch.sh" "$TMP/assets/util_functions.sh" "$PATCH_DIR/"
cp "$TMP/lib/arm64-v8a/libmagisk.so" "$PATCH_DIR/magisk"
cp "$TMP/lib/arm64-v8a/libmagiskinit.so" "$PATCH_DIR/magiskinit"
cp "$TMP/lib/arm64-v8a/libinit-ld.so" "$PATCH_DIR/init-ld"
cp "$TMP/lib/x86_64/libmagiskboot.so" "$PATCH_DIR/magiskboot"
chmod 755 "$PATCH_DIR/magiskboot"
ls -l "$PATCH_DIR"
echo "Done. Patch a boot image with: ./scripts/patch_boot_magisk.sh <boot.img> [out.img]"
