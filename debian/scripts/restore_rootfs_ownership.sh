#!/bin/bash
# Restore ownership / setuid bits on the LDASP Debian rootfs after a bad `chown -R kai:kai`.
# Uses the host (same Debian trixie) as reference for non-root owners/groups and setuid files.
set -euo pipefail
ROOT="${1:-/home/kai/ldasp-debian/rootfs}"
ROOT="$(cd "$ROOT" && pwd)"
export LC_ALL=C

echo "=== [1] base ownership: root:root, except /home/kai ==="
chown -R root:root "$ROOT"
chown -R kai:kai "$ROOT/home/kai"

echo "=== [2] copy non-root owners/groups from host for matching paths ==="
changed=0
while IFS= read -r -d '' p; do
    rel="${p#$ROOT}"
    [ "$rel" = "/home" ] || [ "$rel" = "/home/kai" ] && continue
    case "$rel" in /home/kai/*) continue;; esac
    h="/$rel"
    [ -e "$h" ] || continue
    [ -L "$p" ] || [ -L "$h" ] && continue
    # host stat: owner group
    read -r u g <<<"$(stat -c '%U %G' "$h")"
    [ "$u" = "root" ] && [ "$g" = "root" ] && continue
    # only apply if user exists in rootfs passwd and group in rootfs group
    grep -q "^$u:" "$ROOT/etc/passwd" || u=root
    grep -q "^$g:" "$ROOT/etc/group" || g=root
    if [ "$u" != "root" ] || [ "$g" != "root" ]; then
        chown "$u:$g" "$p"
        changed=$((changed+1))
    fi
done < <(find "$ROOT/etc" "$ROOT/var/mail" "$ROOT/var/log" "$ROOT/var/lib/systemd" "$ROOT/var/lib/NetworkManager" "$ROOT/var/lib/polkit-1" "$ROOT/var/lib/misc" "$ROOT/var/lib/AccountsService" -xdev -print0 2>/dev/null)
echo "non-root owner/group restored on $changed paths"

echo "=== [3] explicit special ownership ==="
[ -f "$ROOT/etc/shadow" ] && chown root:shadow "$ROOT/etc/shadow" && chmod 640 "$ROOT/etc/shadow"
[ -f "$ROOT/etc/gshadow" ] && chown root:shadow "$ROOT/etc/gshadow" && chmod 640 "$ROOT/etc/gshadow"
for f in "$ROOT"/etc/shadow- "$ROOT"/etc/gshadow-; do
    [ -f "$f" ] && chown root:shadow "$f" && chmod 640 "$f"
done
[ -d "$ROOT/var/mail" ] && chown root:mail "$ROOT/var/mail" && chmod 2775 "$ROOT/var/mail"
[ -d "$ROOT/var/log/journal" ] && chown root:systemd-journal "$ROOT/var/log/journal" && chmod 2755 "$ROOT/var/log/journal"

echo "=== [4] restore setuid/setgid modes ==="
setid() {
    local mode="$1" path="$2"; shift 2
    [ -e "$ROOT/$path" ] || return 0
    chown "$@" "$ROOT/$path"
    chmod "$mode" "$ROOT/$path"
    echo "  $mode $* $path"
}
# setuid root binaries (4755)
for f in usr/bin/sudo usr/bin/su usr/bin/passwd usr/bin/chfn usr/bin/chsh \
         usr/bin/newgrp usr/bin/gpasswd usr/bin/mount usr/bin/umount \
         usr/lib/openssh/ssh-keysign usr/lib/polkit-1/polkit-agent-helper-1 \
         usr/bin/fusermount3; do
    setid 4755 "$f" root:root
done
# setgid shadow (2755)
for f in usr/sbin/unix_chkpwd usr/bin/chage usr/bin/expiry; do
    setid 2755 "$f" root:shadow
done
# setgid utmp (2755)
setid 2755 usr/lib/aarch64-linux-gnu/utempter/utempter root:utmp
# setgid _ssh (2755)
setid 2755 usr/bin/ssh-agent root:_ssh
# dbus launch helper (4754)
setid 4754 usr/lib/dbus-1.0/dbus-daemon-launch-helper root:messagebus
# xorg legacy wrapper (installed later by post_rootfs_fixes.sh; restore if present)
setid 6755 usr/lib/xorg/Xorg.wrap root:root

echo "=== [5] verify ==="
for f in usr/bin/sudo usr/bin/su usr/bin/passwd usr/bin/mount etc/shadow usr/sbin/unix_chkpwd usr/lib/dbus-1.0/dbus-daemon-launch-helper usr/lib/openssh/ssh-keysign usr/lib/polkit-1/polkit-agent-helper-1 home/kai; do
    stat -c '%A %U:%G %n' "$ROOT/$f" 2>/dev/null || echo "MISS $f"
done
echo "OWNERSHIP_RESTORE_DONE"
