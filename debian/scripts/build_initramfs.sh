#!/bin/bash
# NOTE: paths default to the LDASP reference build layout; override with env vars.
# Build LDASP busybox initramfs (cpio.gz)
set -euo pipefail
BASE=${LDASP_DEBIAN_DIR:-/home/kai/ldasp-debian}
STAGE="$BASE/initramfs/stage"
BB=${LKPREP_DIR:-/home/kai/lkandroid/linuxprep}/bbroot/usr/bin/busybox
OUT="$BASE/initramfs/initramfs.cpio.gz"

rm -rf "$STAGE"
mkdir -p "$STAGE/bin" "$STAGE/dev" "$STAGE/proc" "$STAGE/sys" "$STAGE/root" "$STAGE/mnt" "$STAGE/run" "$STAGE/tmp"
cp "$BB" "$STAGE/bin/busybox"
chmod 755 "$STAGE/bin/busybox"
cp "$BASE/initramfs/init" "$STAGE/init"
chmod 755 "$STAGE/init"

# syntax check with qemu-user
qemu-aarch64-static "$STAGE/bin/busybox" sh -n "$STAGE/init"

cd "$STAGE"
find . -print0 | sort -z | cpio --null -o -H newc --owner 0:0 2>/dev/null | gzip -9 > "$OUT"
ls -lh "$OUT"
echo INITRAMFS_DONE
