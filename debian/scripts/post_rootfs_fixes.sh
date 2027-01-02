#!/bin/bash
# Post-build fixes for the LDASP Debian rootfs (idempotent; run as root).
# Handles: ownership after chown -R, setuid bits, firmware symlink, fstab root entry,
# NetworkManager usb0 unmanaged, Xorg wrapper (xserver-xorg-legacy).
set -euo pipefail
ROOT="${1:-/home/kai/ldasp-debian/rootfs}"
ROOT="$(cd "$ROOT" && pwd)"
export DEBIAN_FRONTEND=noninteractive LC_ALL=C

echo "=== [1] ownership ==="
if [ "$(stat -c %U "$ROOT/usr/bin/sudo" 2>/dev/null || true)" = "kai" ]; then
    echo "rootfs is kai-owned -> restoring ownership/setuid via restore_rootfs_ownership.sh"
    bash "$(dirname "$0")/restore_rootfs_ownership.sh" "$ROOT"
else
    echo "ownership looks OK (sudo owned by root); fixing /home/kai only"
    chown -R kai:kai "$ROOT/home/kai"
    [ -d "$ROOT/tmp" ] && chmod 1777 "$ROOT/tmp"
fi

echo "=== [4] firmware: /usr/lib/firmware -> /vendor/firmware ==="
rm -rf "$ROOT/usr/lib/firmware"
ln -sfn /vendor/firmware "$ROOT/usr/lib/firmware"
readlink "$ROOT/usr/lib/firmware"

echo "=== [5] fstab: root + tmpfs /tmp ==="
cat > "$ROOT/etc/fstab" <<'EOF'
LABEL=ldasp-system  /     ext4   rw,noatime  0 0
tmpfs               /tmp  tmpfs  defaults,noatime,mode=1777  0 0
EOF
cat "$ROOT/etc/fstab"

echo "=== [6] NetworkManager: usb0 unmanaged ==="
mkdir -p "$ROOT/etc/NetworkManager/conf.d"
cat > "$ROOT/etc/NetworkManager/conf.d/10-ldasp.conf" <<'EOF'
[main]
ignore-carrier=true

[keyfile]
unmanaged-devices=interface-name:usb0
EOF

echo "=== [7] Xwrapper (xserver-xorg-legacy) ==="
QEMU=/usr/bin/qemu-aarch64-static
if [ -x "$QEMU" ] && [ -f "$ROOT/etc/debian_version" ] && [ ! -e "$ROOT/usr/bin/qemu-aarch64-static" ]; then
    cp "$QEMU" "$ROOT/usr/bin/qemu-aarch64-static"
fi
chroot "$ROOT" apt-get update -qq
chroot "$ROOT" apt-get install -y --no-install-recommends xserver-xorg-legacy
cat > "$ROOT/etc/X11/Xwrapper.config" <<'EOF'
allowed_users=console
needs_root_rights=auto
EOF
chroot "$ROOT" apt-get clean
rm -f "$ROOT/usr/bin/qemu-aarch64-static"
rm -rf "$ROOT"/var/lib/apt/lists/* "$ROOT"/var/cache/apt/archives/*.deb 2>/dev/null || true

echo "=== [8] verify ==="
for f in usr/bin/sudo usr/bin/passwd usr/bin/su usr/bin/mount; do
    stat -c '%A %U:%G %n' "$ROOT/$f" 2>/dev/null || echo "MISS $f"
done
stat -c '%A %U:%G %n' "$ROOT/etc/shadow" "$ROOT/etc/ssh/ssh_host_rsa_key" "$ROOT/home/kai" "$ROOT/usr/lib/firmware" 2>/dev/null || true
echo "POST_FIXES_DONE"
