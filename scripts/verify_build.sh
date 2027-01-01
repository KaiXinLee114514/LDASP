#!/bin/bash
# Inspect LDASP build artifacts without a device.
#
# Usage: ./scripts/verify_build.sh [OUT_DIR]
#   OUT_DIR default: $HOME/lkandroid/los20/out/target/product/sagit
#   MAGISKBOOT env: path to a host x86_64 magiskboot (default: /home/kai/lkandroid/magisk_patch/magiskboot)
#
# Checks: DTB first-stage fstab (rw /system), system.img ext4 features + preinstalled files,
# vendor fstab/init, and the built OTA zip contents.
set -u
OUT="${1:-${OUT_DIR:-$HOME/lkandroid/los20/out/target/product/sagit}}"
MAGISKBOOT="${MAGISKBOOT:-/home/kai/lkandroid/magisk_patch/magiskboot}"
TMP=$(mktemp -d /tmp/ldasp-verify-XXXXXX)
trap 'rm -rf "$TMP"' EXIT

BOOT="${OUT}/boot.img"
ZIP=$(ls "$OUT"/lk_sagit-ota-*.zip "$OUT"/lineage-*.zip 2>/dev/null | head -1 || true)
DEBUGFS=$(command -v debugfs || echo /sbin/debugfs)
DUMPE2FS=$(command -v dumpe2fs || echo /sbin/dumpe2fs)
SIMG2IMG=$(command -v simg2img || echo /usr/bin/simg2img)

echo "===== output dir: $OUT ====="
ls -lh "$OUT"/*.zip "$OUT"/*.img 2>/dev/null

if [ -n "${ZIP:-}" ]; then
  echo "===== OTA zip contents ====="
  unzip -l "$ZIP" | grep -E "\.img$|new\.dat|transfer\.list" || true
fi

# Convert an android sparse image to a raw ext4 file in $TMP.
raw_of() {
  local img="$1"
  local name="$2"
  local raw="$TMP/$name.raw"
  if file -b "$img" 2>/dev/null | grep -qi "sparse"; then
    "$SIMG2IMG" "$img" "$raw" 2>/dev/null || return 1
  else
    cp "$img" "$raw" || return 1
  fi
  echo "$raw"
}

# Print inode size of a path inside raw ext4 image (empty if missing).
fsize() {
  local raw="$1" path="$2"
  "$DEBUGFS" -R "stat $path" "$raw" 2>/dev/null |
    awk '/Size:/ { for (i = 1; i <= NF; i++) if ($i == "Size:") { print $(i + 1); exit } }'
}

check_file() {
  local raw="$1" path="$2" label="$3" sz
  sz=$(fsize "$raw" "$path")
  if [ -n "$sz" ]; then
    echo "  $label  $sz bytes"
  else
    echo "  $label  MISSING" >&2
  fi
}

if [ -f "$BOOT" ] && [ -x "$MAGISKBOOT" ]; then
  echo "===== boot.img DTB fstab (system should be rw) ====="
  ( cd "$TMP" && "$MAGISKBOOT" unpack "$BOOT" >/dev/null 2>&1 && \
    "$MAGISKBOOT" dtb kernel_dtb print 2>/dev/null | \
    grep -aE "fstab|\\[dev\\]|\\[type\\]|\\[mnt_flags\\]|\\[fsmgr_flags\\]" | head -60 )
elif [ ! -f "$BOOT" ]; then
  echo "WARNING: boot.img not found at $BOOT" >&2
fi

if [ -f "$OUT/system.img" ]; then
  echo "===== system.img ====="
  file "$OUT/system.img"
  if RAW=$(raw_of "$OUT/system.img" system); then
    "$DUMPE2FS" -h "$RAW" 2>/dev/null | grep -E "Filesystem features|Block count|Block size|Filesystem volume name"
    if "$DUMPE2FS" -h "$RAW" 2>/dev/null | grep -q "shared_blocks"; then
      echo "  WARNING: shared_blocks is set (system will not be truly writable)" >&2
    fi
    # system.img root is the system partition (SAR layout): files live under /system/
    check_file "$RAW" system/bin/lkbusybox "system/bin/lkbusybox"
    check_file "$RAW" system/bin/lklinux "system/bin/lklinux"
    check_file "$RAW" system/linux/lklinux.tar.gz "system/linux/lklinux.tar.gz"
    check_file "$RAW" system/etc/lkandroid/Magisk-v31.1.apk "system/etc/lkandroid/Magisk-v31.1.apk"
    check_file "$RAW" system/etc/lkandroid/README.txt "system/etc/lkandroid/README.txt"
    check_file "$RAW" system/app/LkTerminal/LkTerminal.apk "system/app/LkTerminal/LkTerminal.apk"
    check_file "$RAW" system/lib64/libjni_terminal.so "system/lib64/libjni_terminal.so"
  fi
fi

if [ -f "$OUT/vendor.img" ]; then
  echo "===== vendor.img ====="
  file "$OUT/vendor.img"
  if RAW=$(raw_of "$OUT/vendor.img" vendor); then
    check_file "$RAW" etc/fstab.qcom "vendor/etc/fstab.qcom"
    check_file "$RAW" etc/init/hw/init.target.rc "vendor/etc/init/hw/init.target.rc"
    echo "--- vendor fstab ---"
    "$DEBUGFS" -R "cat etc/fstab.qcom" "$RAW" 2>/dev/null | grep -E "system|vendor|cust|userdata|^#"
  fi
fi
