#!/bin/bash
# NOTE: paths default to the LDASP reference build layout; override with env vars.
# LDASP Debian (Mi 6 / sagit) rootfs builder — LDASP 2.0
# debootstrap trixie arm64 -> systemd + NetworkManager + Xorg(fbdev) + LightDM + XFCE
# + LDASP Launcher + ldasp-policyd policy service/database + tools
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
OVERLAY="$HERE/../overlay"
ROOT=${LDASP_DEBIAN_DIR:-/home/kai/ldasp-debian}/rootfs
LOGDIR=${LDASP_DEBIAN_DIR:-/home/kai/ldasp-debian}/logs
mkdir -p "$LOGDIR"
exec > >(tee -a "$LOGDIR/rootfs-build.log") 2>&1
export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C

echo "=== [$(date +%H:%M:%S)] LDASP Debian rootfs build start ==="
rm -rf "$ROOT"; mkdir -p "$ROOT"

echo "=== [1] debootstrap first stage ==="
/usr/sbin/debootstrap --arch=arm64 --variant=minbase --foreign \
  --include=ca-certificates,apt trixie "$ROOT" http://mirrors.aliyun.com/debian

cp /usr/bin/qemu-aarch64-static "$ROOT/usr/bin/qemu-aarch64-static"
cat > "$ROOT/etc/apt/sources.list" <<'EOF'
deb http://mirrors.aliyun.com/debian trixie main contrib non-free non-free-firmware
deb http://mirrors.aliyun.com/debian trixie-updates main contrib non-free non-free-firmware
deb http://mirrors.aliyun.com/debian-security trixie-security main contrib non-free non-free-firmware
EOF
mkdir -p "$ROOT/etc/apt/apt.conf.d"
cat > "$ROOT/etc/apt/apt.conf.d/80ldasp" <<'EOF'
Acquire::Retries "6";
Acquire::http::Timeout "45";
Acquire::https::Timeout "45";
EOF

echo "=== [2] second stage ==="
chroot "$ROOT" /debootstrap/debootstrap --second-stage

echo "=== [3] apt update ==="
chroot "$ROOT" apt-get update

echo "=== [4] install packages ==="
PKGS="systemd systemd-sysv systemd-timesyncd udev dbus dbus-x11 kmod util-linux mount procps psmisc bash coreutils grep sed gawk findutils tar gzip bzip2 xz-utils zstd less vim nano file ca-certificates curl wget git rsync unzip zip locales tzdata sudo openssh-server openssh-client e2fsprogs dosfstools exfatprogs fdisk parted iproute2 iputils-ping dnsutils net-tools ethtool pciutils usbutils htop screen network-manager wpasupplicant iw rfkill wireless-regdb dnsmasq-base nftables polkitd xserver-xorg xserver-xorg-core xserver-xorg-video-fbdev xserver-xorg-legacy xserver-xorg-input-libinput xserver-xorg-input-evdev xinit x11-apps x11-xserver-utils xauth xfonts-base fonts-dejavu-core fonts-noto-cjk firefox-esr lightdm lightdm-gtk-greeter xfce4 xfce4-terminal thunar xfce4-appfinder xfce4-taskmanager elementary-xfce-icon-theme adwaita-icon-theme python3 python3-venv python3-gi gir1.2-gtk-3.0 gcc g++ make libc6-dev pkg-config console-setup kbd"
chroot "$ROOT" apt-get install -y --no-install-recommends $PKGS
chroot "$ROOT" apt-get clean

echo "=== [5] apply LDASP configs ==="

# hostname / hosts
echo "ldasp" > "$ROOT/etc/hostname"
cat > "$ROOT/etc/hosts" <<'EOF'
127.0.0.1       localhost
127.0.1.1       ldasp
::1             localhost ip6-localhost ip6-loopback
EOF

# timezone
ln -sf /usr/share/zoneinfo/Asia/Shanghai "$ROOT/etc/localtime"
echo "Asia/Shanghai" > "$ROOT/etc/timezone"

# locale
echo "en_US.UTF-8 UTF-8" > "$ROOT/etc/locale.gen"
echo "zh_CN.UTF-8 UTF-8" >> "$ROOT/etc/locale.gen"
chroot "$ROOT" locale-gen
cat > "$ROOT/etc/default/locale" <<'EOF'
LANG=en_US.UTF-8
EOF

# user kai + password + sudo
for g in sudo adm video audio input plugdev netdev dialout bluetooth render; do chroot "$ROOT" groupadd -f "$g"; done
chroot "$ROOT" useradd -m -s /bin/bash -G sudo,adm,video,audio,input,plugdev,netdev,dialout,bluetooth,render kai
echo "kai:ldasp" | chroot "$ROOT" chpasswd
chroot "$ROOT" passwd -l root >/dev/null
mkdir -p "$ROOT/etc/sudoers.d"
cat > "$ROOT/etc/sudoers.d/010-ldasp" <<'EOF'
kai ALL=(ALL) NOPASSWD: ALL
EOF
chmod 440 "$ROOT/etc/sudoers.d/010-ldasp"

# fstab: root (label from build_systemimage.sh) + tmpfs /tmp (vendor/persist mounted by initramfs)
cat > "$ROOT/etc/fstab" <<'EOF'
LABEL=ldasp-system  /     ext4   rw,noatime  0 0
tmpfs               /tmp  tmpfs  defaults,noatime,mode=1777  0 0
EOF

# ---- SSH ----
mkdir -p "$ROOT/etc/ssh/sshd_config.d"
cat > "$ROOT/etc/ssh/sshd_config.d/10-ldasp.conf" <<'EOF'
PermitRootLogin no
PasswordAuthentication yes
PubkeyAuthentication yes
UseDNS no
EOF
chroot "$ROOT" ssh-keygen -A

# ---- USB net (RNDIS gadget usb0): static IP 192.168.42.1 + dnsmasq DHCP + NAT ----
cat > "$ROOT/usr/local/sbin/ldasp-usbnet.sh" <<'EOF'
#!/bin/sh
# usb0 static address + dnsmasq DHCP + NAT (runs as ldasp-usbnet.service)
for i in $(seq 1 60); do
    [ -e /sys/class/net/usb0 ] && break
    sleep 1
done
ip link set usb0 up 2>/dev/null || true
ip addr replace 192.168.42.1/24 dev usb0 2>/dev/null || true
sysctl -q -w net.ipv4.ip_forward=1 2>/dev/null || true
nft -f /etc/nftables.conf 2>/dev/null || true
exec dnsmasq -k --conf-file=/etc/dnsmasq.d/ldasp-usb0.conf
EOF
chmod 755 "$ROOT/usr/local/sbin/ldasp-usbnet.sh"

mkdir -p "$ROOT/etc/dnsmasq.d"
cat > "$ROOT/etc/dnsmasq.d/ldasp-usb0.conf" <<'EOF'
interface=usb0
bind-interfaces
dhcp-range=192.168.42.100,192.168.42.200,255.255.255.0,12h
dhcp-option=option:router,192.168.42.1
dhcp-option=option:dns-server,192.168.42.1,223.5.5.5
dhcp-leasefile=/var/lib/misc/dnsmasq.usb0.leases
EOF

cat > "$ROOT/etc/nftables.conf" <<'EOF'
table ip ldasp-nat {
    chain postrouting {
        type nat hook postrouting priority 100;
        oifname "usb0" masquerade
    }
}
EOF

cat > "$ROOT/etc/systemd/system/ldasp-usbnet.service" <<'EOF'
[Unit]
Description=LDASP USB net (usb0 192.168.42.1 + dnsmasq + NAT)
After=network.target
Before=network-online.target

[Service]
Type=simple
ExecStart=/usr/local/sbin/ldasp-usbnet.sh
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

# ---- NetworkManager ----
cat > "$ROOT/etc/NetworkManager/conf.d/10-ldasp.conf" <<'EOF'
[main]
ignore-carrier=true

[keyfile]
unmanaged-devices=interface-name:usb0
EOF

# ---- console autologin (tty1 + USB serial ttyGS0) ----
mkdir -p "$ROOT/etc/systemd/system/getty@tty1.service.d"
cat > "$ROOT/etc/systemd/system/getty@tty1.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin kai --noclear %I $TERM
EOF
mkdir -p "$ROOT/etc/systemd/system/serial-getty@ttyGS0.service.d"
cat > "$ROOT/etc/systemd/system/serial-getty@ttyGS0.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin kai --keep-baud 115200,57600,38400,9600 %I $TERM
EOF

# ---- Xorg fbdev ----
mkdir -p "$ROOT/etc/X11/xorg.conf.d"
cat > "$ROOT/etc/X11/xorg.conf.d/20-ldasp-fbdev.conf" <<'EOF'
Section "Device"
    Identifier "msmfb"
    Driver "fbdev"
    Option "fbdev" "/dev/fb0"
EndSection

Section "Monitor"
    Identifier "panel"
EndSection

Section "Screen"
    Identifier "screen0"
    Device "msmfb"
    Monitor "panel"
    DefaultDepth 24
EndSection

Section "ServerLayout"
    Identifier "layout0"
    Screen "screen0"
EndSection
EOF

cat > "$ROOT/etc/X11/Xwrapper.config" <<'EOF'
allowed_users=console
needs_root_rights=auto
EOF

# ---- LDASP 2.0 desktop: XFCE + LightDM autologin + LDASP Launcher/policy ----
# overlay: /usr/local/bin/{ldasp-launcher,ldasp-policyd,policyctl,ldasp-apk-run},
#          XFCE xfconf defaults, LightDM autologin, autostart + .desktop entries
cp -R "$OVERLAY/." "$ROOT/"
# overlay files are created by the builder user; keep system paths root-owned / 755 (don't let cp -a
# overwrite /etc or /usr metadata), only /home/kai belongs to kai.
chown root:root "$ROOT/etc" "$ROOT/usr" "$ROOT/usr/local" "$ROOT/usr/local/bin" "$ROOT/usr/share" \
                 "$ROOT/usr/share/applications" "$ROOT/usr/share/xsessions" \
                 "$ROOT/etc/xdg" "$ROOT/etc/xdg/autostart" "$ROOT/etc/systemd" "$ROOT/etc/systemd/system" \
                 "$ROOT/etc/lightdm" "$ROOT/etc/lightdm/lightdm.conf.d" "$ROOT/home" 2>/dev/null || true
chmod 755 "$ROOT/etc" "$ROOT/usr" "$ROOT/usr/local" "$ROOT/usr/local/bin" "$ROOT/usr/share" \
          "$ROOT/usr/share/applications" "$ROOT/usr/share/xsessions" \
          "$ROOT/etc/xdg" "$ROOT/etc/xdg/autostart" "$ROOT/etc/systemd" "$ROOT/etc/systemd/system" \
          "$ROOT/etc/lightdm" "$ROOT/etc/lightdm/lightdm.conf.d" "$ROOT/home" 2>/dev/null || true
chown -R root:root "$ROOT/usr/local/bin" "$ROOT/usr/share/applications" "$ROOT/usr/share/xsessions" \
                   "$ROOT/etc/xdg/autostart" "$ROOT/etc/systemd/system" "$ROOT/etc/lightdm"
chmod 755 "$ROOT/usr/local/bin/"* 2>/dev/null || true
chmod 644 "$ROOT/usr/share/applications/"*.desktop "$ROOT/etc/xdg/autostart/"*.desktop \
          "$ROOT/usr/share/xsessions/"*.desktop "$ROOT/etc/lightdm/lightdm.conf.d/"*.conf \
          "$ROOT/etc/systemd/system/ldasp-policyd.service" 2>/dev/null || true
chown -R kai:kai "$ROOT/home/kai"
chmod 755 "$ROOT/home/kai"
find "$ROOT/home/kai/.config" -type f -exec chmod 644 {} + 2>/dev/null || true

# .xinitrc fallback (console startx) -> XFCE
cat > "$ROOT/home/kai/.xinitrc" <<'EOF'
#!/bin/sh
exec startxfce4
EOF
chmod 755 "$ROOT/home/kai/.xinitrc"
chown kai:kai "$ROOT/home/kai/.xinitrc"

# APK drop folders + policy database seed
mkdir -p "$ROOT/home/kai/apks" "$ROOT/var/lib/ldasp"
chmod 755 "$ROOT/home/kai/apks" "$ROOT/var/lib/ldasp"
chown kai:kai "$ROOT/home/kai/apks"
chroot "$ROOT" /usr/local/bin/ldasp-policyd --init-only --db /var/lib/ldasp/policy.db

cat > "$ROOT/home/kai/.bashrc" <<'EOF'
# ~/.bashrc for LDASP Debian
export PS1='\[\e[1;32m\]kai@ldasp\[\e[0m\]:\[\e[1;34m\]\w\[\e[0m\]\$ '
alias ll='ls -l'
alias startx='startx -- -nolisten tcp'
alias x='startx'
alias launcher='ldasp-launcher'
alias apps='policyctl rules; echo; policyctl log 10'
EOF
chown kai:kai "$ROOT/home/kai/.bashrc"

# ---- ldasp issue / motd ----
cat > "$ROOT/etc/issue" <<'EOF'
LDASP 2.0 (Mi 6 / sagit)  \n \l

tty1 console: autologin kai | USB serial: ttyGS0 | root: sudo -i
USB net: usb0 192.168.42.1 (SSH kai@192.168.42.1)
Desktop: LightDM autologin kai -> XFCE + LDASP Launcher (APK + DEB)
Fallback X11: startx | Policy: policyctl status / rules / log
EOF

# ---- firmware paths ----
# kernel fw loader searches /lib/firmware; point it at Android vendor firmware
# (Debian trixie is merged-/usr: /lib -> usr/lib)
mkdir -p "$ROOT/usr/lib"
rm -rf "$ROOT/usr/lib/firmware"
ln -sfn /vendor/firmware "$ROOT/usr/lib/firmware"

# ---- nvme-ish / misc dirs ----
mkdir -p "$ROOT/vendor" "$ROOT/persist" "$ROOT/data" "$ROOT/mnt" "$ROOT/srv"
chmod 755 "$ROOT/vendor" "$ROOT/persist" "$ROOT/data" "$ROOT/mnt" "$ROOT/srv"

# ---- systemd enable ----
chroot "$ROOT" systemctl enable ssh.service NetworkManager.service ldasp-usbnet.service systemd-timesyncd.service ldasp-policyd.service lightdm.service getty@tty1.service serial-getty@ttyGS0.service

echo "=== [6] cleanup ==="
rm -rf "$ROOT"/debootstrap "$ROOT"/usr/bin/qemu-aarch64-static
rm -rf "$ROOT"/var/lib/apt/lists/* "$ROOT"/var/cache/apt/archives/*.deb "$ROOT"/var/lib/apt/lists/partial/* 2>/dev/null || true
chroot "$ROOT" apt-get clean >/dev/null 2>&1 || true

echo "=== [7] report ==="
# NOTE: do NOT chown the whole tree to kai (would break setuid/sudo/ssh keys); only /home/kai is kai-owned.
chmod 1777 "$ROOT/tmp"
du -sh "$ROOT"
echo "--- packages count ---"
chroot "$ROOT" dpkg-query -W -f='${Package} ${Version}\n' > "$LOGDIR/rootfs-packages.txt" 2>/dev/null || true
wc -l < "$LOGDIR/rootfs-packages.txt"
echo "=== [$(date +%H:%M:%S)] ROOTFS DONE ==="
