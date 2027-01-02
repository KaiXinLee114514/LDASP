#!/bin/bash
# NOTE: paths default to the LDASP reference build layout; override with env vars.
# Build LDASP Debian system.img (ext4, 5 GiB partition, sparse) from rootfs/
set -euo pipefail
BASE=${LDASP_DEBIAN_DIR:-/home/kai/ldasp-debian}
ROOT="$BASE/rootfs"
OUT="$BASE/out"
mkdir -p "$OUT"

RAW="$OUT/system-raw.img"
SPARSE="$OUT/system.img"

[ -x "$ROOT/sbin/init" ] || { echo "ERROR: rootfs not ready ($ROOT/sbin/init missing)"; exit 1; }
[ -e "$ROOT/usr/bin/openbox" ] || echo "WARN: openbox missing"
[ -e "$ROOT/usr/bin/firefox-esr" ] || echo "WARN: firefox-esr missing"
[ -e "$ROOT/usr/sbin/NetworkManager" ] || echo "WARN: NetworkManager missing"

echo "=== rootfs size ==="
du -sh "$ROOT"

echo "=== mkfs.ext4 (ext4 features trimmed for kernel 4.4) ==="
rm -f "$RAW"
truncate -s 5368709120 "$RAW"
/sbin/mkfs.ext4 -q -F -L ldasp-system -I 256 \
  -O extent,ext_attr,dir_index,filetype,sparse_super,large_file,huge_file,dir_nlink,extra_isize,flex_bg \
  -d "$ROOT" "$RAW"

echo "=== fsck (read-only) ==="
/sbin/e2fsck -fn "$RAW" | tail -4

echo "=== sanity checks ==="
for f in sbin/init usr/bin/ssh usr/bin/startx usr/bin/openbox usr/bin/xterm usr/bin/gcc usr/bin/python3 \
         usr/bin/curl usr/bin/git usr/sbin/NetworkManager etc/systemd/system/ldasp-usbnet.service \
         etc/systemd/system/multi-user.target.wants/ssh.service etc/X11/xorg.conf.d/20-ldasp-fbdev.conf; do
  if [ -e "$ROOT/$f" ]; then echo "OK   $f"; else echo "MISS $f"; fi
done
echo "firmware symlink: $(readlink "$ROOT/usr/lib/firmware" 2>/dev/null || echo MISSING)"

echo "=== sparse ==="
img2simg "$RAW" "$SPARSE"
ls -lh "$RAW" "$SPARSE"
echo SYSTEMIMAGE_DONE
