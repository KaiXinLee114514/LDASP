#!/bin/bash
# NOTE: paths default to the LDASP reference build layout; override with env vars.
# Assemble LDASP Debian boot.img: new kernel (Image.gz-dtb) + busybox initramfs
set -euo pipefail
BASE=${LDASP_DEBIAN_DIR:-/home/kai/ldasp-debian}
LOS=${LOS20_DIR:-/home/kai/lkandroid/los20}
OUT="$BASE/out"
mkdir -p "$OUT"

KERNEL="$LOS/out/target/product/sagit/obj/KERNEL_OBJ/arch/arm64/boot/Image.gz-dtb"
INITRAMFS="$BASE/initramfs/initramfs.cpio.gz"
MKBOOTIMG="$LOS/out/host/linux-x86/bin/mkbootimg"

[ -f "$KERNEL" ] || { echo "ERROR: kernel Image.gz-dtb not found: $KERNEL"; exit 1; }
[ -f "$INITRAMFS" ] || { echo "ERROR: initramfs not found: $INITRAMFS"; exit 1; }

CMDLINE="androidboot.console=ttyMSM0 androidboot.hardware=qcom msm_rtb.filter=0x37 ehci-hcd.park=3 service_locator.enable=1 swiotlb=2048 loop.max_part=7 console=tty0 console=ttyGS0,115200 selinux=0"

"$MKBOOTIMG" \
  --kernel "$KERNEL" \
  --ramdisk "$INITRAMFS" \
  --cmdline "$CMDLINE" \
  --base 0x00000000 \
  --kernel_offset 0x00008000 \
  --ramdisk_offset 0x01000000 \
  --tags_offset 0x00000100 \
  --pagesize 4096 \
  --header_version 0 \
  --os_version 13.0.0 \
  --os_patch_level 2026-02 \
  --output "$OUT/boot-debian.img"

ls -lh "$OUT/boot-debian.img"
echo BOOTIMAGE_DONE
