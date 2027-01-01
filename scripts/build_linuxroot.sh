#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive
ROOT=/home/kai/lkandroid/linuxroot
rm -rf "$ROOT"; mkdir -p "$ROOT"
echo "[1/6] debootstrap first stage"
debootstrap --arch=arm64 --variant=minbase --foreign --include=ca-certificates,apt trixie "$ROOT" http://mirrors.aliyun.com/debian
cp /usr/bin/qemu-aarch64-static "$ROOT/usr/bin/qemu-aarch64-static"
cat > "$ROOT/etc/apt/sources.list" <<'EOS'
deb http://mirrors.aliyun.com/debian trixie main contrib non-free non-free-firmware
deb http://mirrors.aliyun.com/debian trixie-updates main contrib non-free non-free-firmware
deb http://mirrors.aliyun.com/debian-security trixie-security main contrib non-free non-free-firmware
EOS
echo "[2/6] second stage"
chroot "$ROOT" /debootstrap/debootstrap --second-stage
echo "[3/6] apt update"
chroot "$ROOT" apt-get update
echo "[4/6] install tools"
chroot "$ROOT" apt-get install -y --no-install-recommends bash git curl wget vim less file unzip zip python3 gcc g++ make libc6-dev ca-certificates netbase
echo "[5/6] cleanup"
chroot "$ROOT" apt-get clean
rm -rf "$ROOT"/var/lib/apt/lists/* "$ROOT"/var/cache/apt/archives/*.deb "$ROOT"/debootstrap "$ROOT"/usr/bin/qemu-aarch64-static
cat > "$ROOT/etc/lklinux-release" <<'EOS'
LKAndroid Linux (Debian arm64 chroot)
EOS
echo "[6/6] tar"
cd /home/kai/lkandroid
tar --zstd -cf linuxroot.tar.zst linuxroot
ls -lh linuxroot.tar.zst
echo DONE
