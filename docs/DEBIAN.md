# LDASP Debian 底层（Mi 6 / sagit）

> 目标：让小米 6 真正跑 **Debian（systemd）**——X11 + openbox + xterm + Firefox ESR，
> 同时保留从 `boot-debian.img` 启动的能力。不是 KDE，也不是 GNOME；刷回 Android 只需重新刷
> LDASP Android 的 `system.img` / `boot` / `vendor`（见文末「回滚」）。
>
> 状态：**镜像已构建完成（2027-01-02 08:31），等待真机验证**。KKernel 暂停期间的主线。

## 为什么走"Android 内核 + Debian rootfs"路线

- 内核照旧用 LineageOS 20 的 `xiaomi/msm8998` 4.4 内核（sagit 设备树、触摸/电源/显示/散热/基带
  都是现成的），只打开 Debian 需要的配置（`DEVTMPFS`、`FHANDLE`、`SYSVIPC`、cgroups、
  `VT`/`FRAMEBUFFER_CONSOLE`、`BINFMT_MISC`、USB configfs ACM+RNDIS 等），并修掉原厂 Android
  内核开启 `VT` 后暴露的两处编译问题。
- `/system` 分区直接放 Debian arm64 rootfs（ext4，5 GiB），`/vendor` 仍挂 `cust` 分区（固件/WiFi），
  `persist` 挂 `/persist`。
- boot 镜像 = 新内核（含 rw `/system` 的 DTB fstab）+ 一个小 busybox initramfs：先拉起 USB
  gadget（`ttyGS0` 串口控制台 + RNDIS `usb0` 网卡），挂好 `/system`、`/vendor`、`/persist`，
  然后 `switch_root /sbin/init` 给 systemd。
- 用 initramfs 而不是直接内核 root= 的原因：Mi 6 的 USB gadget、vendor/persist 分区挂载和
  `/vendor/firmware` 的固件路径都需要在 root 挂载前后做最小化环境准备；busybox initramfs 只有 1 MB。

## 内核改动（`patches/kernel-debian-support.patch`）

| 位置 | 改动 |
|---|---|
| `arch/arm64/configs/sagit_defconfig` | 追加 `DEVTMPFS(_MOUNT)`、`FHANDLE`、`SYSVIPC`、`POSIX_MQUEUE`、`AUTOFS4_FS`、`CGROUP_DEVICE`、`CGROUP_PIDS`、`DEVPTS_MULTIPLE_INSTANCES`、`PID_NS`/`IPC_NS`/`USER_NS`、`VT`/`VT_CONSOLE`/`HW_CONSOLE`/`VT_HW_CONSOLE_BINDING`/`DUMMY_CONSOLE`/`FRAMEBUFFER_CONSOLE`/`FRAMEBUFFER_CONSOLE_DETECT_PRIMARY`/`FONT_8x16`、`BINFMT_MISC`、`EXT4_FS_POSIX_ACL`、`SECURITY_SELINUX_BOOTPARAM`、`USB_CONFIGFS_ACM`、`USB_CONFIGFS_RNDIS`；关闭 `ANDROID_PARANOID_NETWORK`（Debian 普通用户连网必需）；关闭 `USB_CONFIGFS_F_GSI`/`USB_F_GSI`（`rndis.o` 被多模块共用会重复符号） |
| `drivers/video/console/dummycon.c` | 原厂文件在开 `VT` 后编译失败：`con_bmove` 的 `int f` 写成了 `intf`，`dummy_con` 里 3 个回调还是 `DUMMY` 占位 → 改成实际函数 `con_bmove`/`con_set_palette`/`con_scrolldelta` |
| `drivers/usb/gadget/function/rndis.c` | `rndis.o` 被 `usb_f_rndis`/`usb_f_gsi`/`usb_f_qcrndis` 共用（multi-used）时不定义 `KBUILD_MODNAME`，把两处 `module_param`/`MODULE_PARM_DESC` 包进 `#ifdef KBUILD_MODNAME` |

配合既有的 `rw-system-kernel-dts.patch`（DTB fstab `system` `rw,barrier=1,discard` / `fsmgr_flags "wait"`）。

内核编译/打包（`debian/scripts/build_kernel.sh`）：

```bash
source build/envsetup.sh && lunch lk_sagit-userdebug && export LINEAGE_BUILD=sagit
m bootimage -j8        # 产出 out/target/product/sagit/{boot.img,obj/KERNEL_OBJ/.../Image.gz-dtb}
```

## Debian rootfs（`debian/scripts/build_debian_rootfs.sh`）

- `debootstrap --arch=arm64 --variant=minbase --foreign` Debian **trixie**（arm64，qemu-user 二阶段），
  国内源 aliyun；之后 `--no-install-recommends` 安装：
  - 系统：systemd/systemd-sysv/udev/dbus/kmod、util-linux、openssh-server、sudo、locales（en_US.UTF-8 + zh_CN.UTF-8）、tzdata（Asia/Shanghai）
  - 网络：NetworkManager、wpa_supplicant、iw、rfkill、dnsmasq-base、nftables、iproute2、ethtool、curl/wget/git/rsync
  - 显示/桌面：**Xorg + xserver-xorg-video-fbdev + libinput/evdev 驱动 + xinit + xterm + openbox**、
    x11-apps、xfonts-base、fonts-dejavu-core、firefox-esr（**不装 KDE/GNOME**，省空间省内存）；
    `xserver-xorg-legacy` + `/etc/X11/Xwrapper.config`（允许 console 用户无 root 权限直接 `startx`）
  - 开发：gcc/g++/make/libc6-dev/python3/python3-venv/pkg-config、vim/nano/less/screen/htop
- 用户：`kai` / 密码 `ldasp`（sudo NOPASSWD；root 锁定）；主机名 `ldasp`；`/etc/fstab`：`LABEL=ldasp-system /` + `tmpfs /tmp`（root 由 initramfs 先挂好）。
- 自动登录：`getty@tty1` → `kai`（`--noclear`）；`serial-getty@ttyGS0` → `kai`（USB 串口控制台）。
- 桌面：`kai` 的 `.bashrc` 里 `x=startx` / `startx` → `.xinitrc` → `openbox-session`；openbox autostart
  起 `xsetroot` + `xterm`；右键菜单有 Xterm、Firefox ESR、Xeyes、Xclock、Xcalc、sudo Xterm、Reconfig、Exit。
- Xorg：`/etc/X11/xorg.conf.d/20-ldasp-fbdev.conf` —— `Driver "fbdev"`、`Option "fbdev" "/dev/fb0"`；
  内核 4.4 的 `FB_MSM` 提供 `/dev/fb0`（无 DRM/KMS，因此 Wayland 不可用，走 X11）。
- USB 网络：initramfs 里 gadget 拉出 `acm.usb0`（`/dev/ttyGS0`）+ `rndis.usb0`（`usb0`，`ifname=usb0`），
  systemd 服务 `ldasp-usbnet.service` 执行 `/usr/local/sbin/ldasp-usbnet.sh`：
  `usb0` 配 `192.168.42.1/24`、开 `ip_forward`、nftables NAT、dnsmasq 给主机分配 `192.168.42.100-200`
  （网关/DNS 192.168.42.1，上游 DNS 223.5.5.5）。主机（Linux/Windows）接上后会多一个 RNDIS 网卡，
  `ssh kai@192.168.42.1`（密码 `ldasp`）即可登录；没有 RNDIS 驱动时还能用 `ttyGS0` 串口。
- 固件：rootfs 里 `/usr/lib/firmware -> /vendor/firmware`（trixie merged-usr，`/lib` 是 `usr/lib` 软链），
  `/vendor` 来自 cust 分区，WiFi 固件（`/vendor/firmware/wlan/...`）随 vendor.img 提供。

## initramfs（`debian/initramfs/init` + `debian/scripts/build_initramfs.sh`）

纯 busybox sh（静态 arm64 busybox 1.38.0，取自 Debian `busybox-static`）：

1. 挂 `devtmpfs`/`devpts`/`proc`/`sys`，打印 cmdline 到 `/dev/kmsg`。
2. `setup_gadget`：先挂 configfs，建 `usb_gadget/ldasp`（VID 0x18d1、PID 0x4ee7、iSerial `LDASP0001`），
   建 `acm.usb0` + `rndis.usb0`（`ifname=usb0`）并 link 到 `configs/c.1`，等 `/sys/class/udc/*` 出现后绑定。
   这样即使根挂载失败，也能从 `ttyGS0` 得到 emergency shell。
3. 定位分区（读 `/sys/class/block/*/uevent` 的 `PARTNAME`，busybox 没有 blkid；fallback `findfs LABEL=ldasp-system`）：
   `system` → `/root`（ext4 rw，失败退 ro；无 `/sbin/init` 进 emergency）；
   `cust` → `/root/vendor`（ro）；`persist` → `/root/persist`（rw,nodev,nosuid）；
   `dsp` → `/root/vendor/dsp`、`modem` → `/root/vendor/firmware_mnt`（vfat ro）、`bluetooth` → `/root/vendor/bt_firmware`。
4. `mount --move` `/proc` `/sys` `/dev` 到 `/root`，`exec switch_root /root /sbin/init`。

镜像构建：

```bash
debian/scripts/build_initramfs.sh    # → initramfs/initramfs.cpio.gz（约 1 MB）
debian/scripts/build_bootimage.sh    # → out/boot-debian.img（mkbootimg：新内核 + initramfs）
sudo debian/scripts/post_rootfs_fixes.sh   # rootfs 收尾（属主/setuid、固件软链、fstab、xserver-xorg-legacy）
debian/scripts/build_systemimage.sh  # → out/system.img（ext4 5 GiB，sparse；rootfs 装入）
```

`build_systemimage.sh` 特意用 `-O extent,ext_attr,dir_index,filetype,sparse_super,large_file,huge_file,dir_nlink,extra_isize,flex_bg`
避开内核 4.4 不认识的 ext4 特性（`metadata_csum`、`64bit`、`orphan_file` 等）。

## boot 镜像 cmdline

原 Android cmdline +：

```
console=tty0 console=ttyGS0,115200 selinux=0
```

`tty0` 让 fbcon 输出到手机屏幕（`FRAMEBUFFER_CONSOLE`），`ttyGS0` 是 USB 串口控制台，`selinux=0`
关掉 SELinux（Debian 用户态没有 Android sepolicy）。

## 刷机步骤

> 前提：已解锁 Bootloader 的 Mi 6；电脑装好 fastboot/adb；手机能进 fastboot。
> Debian 底层占用 `system`（5 GiB rootfs）；`userdata` 保持原样不动（Debian 不挂载它）。
> **刷之前先备份/保留 LDASP Android 的 `system.img`、`vendor.img`、`boot`（或 TWRP backup）以便回滚。**

1. 下载/取得三个镜像：`boot-debian.img`、`system.img`、`vendor.img`（vendor 可复用 LDASP Android v1 的 `vendor.img`）。
2. 手机关机 → 按住 音量下+电源 进 fastboot：
   ```bash
   fastboot devices
   fastboot flash boot boot-debian.img
   fastboot flash system system.img        # sparse 镜像，fastboot 直接支持；也可先 simg2img
   fastboot flash cust vendor.img          # sagit 的 vendor 分区 GPT 名字叫 cust
   fastboot reboot
   ```
   （若 fastboot 不认 sparse：`simg2img system.img system-raw.img && fastboot flash system system-raw.img`。）
3. 首次开机：屏幕先出 kernel/fbcon 日志（tty0），initramfs 打印 `LDASP-INIT:` 到 kmsg（dmesg）；
   随后 systemd 启动，tty1 自动登录 `kai`；执行 `x` 或 `startx` 进入 X11 + openbox + xterm。
4. USB 连接电脑：出现 RNDIS 网卡（主机拿 192.168.42.100-200），`ssh kai@192.168.42.1`（密码 `ldasp`）；
   也可用串口终端 `/dev/ttyGS0`（115200）直接看 ttyGS0 登录。
5. 若卡住/黑屏：串口或 `adb` 不可用时会落到 emergency shell（ttyGS0）；重进 fastboot 重新刷。

## 回滚到 Android（LDASP v1）

刷回 LDASP Android 的镜像即可（`system.img`、`vendor.img`、`boot` / `magisk-boot.img`，
均在主页 Releases v1.0 的 `ldasp-20.0-*-sagit.zip` 及单独资产里）：

```bash
fastboot flash system <Android system.img>
fastboot flash cust <vendor.img>
fastboot flash boot <magisk-boot.img 或 boot.img>
fastboot reboot
```

`userdata` 没被 Debian 动过（没挂载/没格式化），所以 Android 的用户数据与首次设置仍可恢复
（如遇 FBE/加密不一致再 `fastboot -w`；注意 `-w` 会清数据）。

## 产物与校验（2027-01-02）

本地目录 `/home/kai/lkandroid/release/ldasp-debian-20270102-sagit/`（GitHub Release 同名资产）：

| 文件 | 大小 | SHA256 |
|---|---|---|
| `boot-debian.img` | 15,912,960 B | `c6e3905ac75d704eb20f5ca6f74edd5d8e8ed58f68686135af9eda133f35828d` |
| `system-debian.img` | 1,548,937,920 B（sparse，展开 5 GiB） | `2d3bc3864ae49b169bb8d9cb1b58a5d4e0be0170e6778991a13269cbcbe6a9b4` |
| `vendor.img` | 378,593,512 B（sparse，展开 872 MiB） | `923f9d4509796317bdcd97d626e35544344241214e48304b0b9ca602d2189107` |

- rootfs：485 个包，1.5 GiB；`system-debian.img` 内含 `/usr/bin/sudo`(4755 root)、`/etc/shadow`(640 root:shadow)、
  `/usr/lib/xorg/Xorg.wrap`(6755)、`/usr/lib/firmware -> /vendor/firmware`、`/sbin/init -> ../lib/systemd/systemd`，
  已用 `debugfs` 与 `e2fsck -fn` 校验；DTB fstab 已确认 `rw,barrier=1,discard` / `fsmgr_flags wait`。
- 校验文件：同目录 `SHA256SUMS` / `MD5SUMS`。

## 已知风险 / 待真机确认

- **尚未在真机跑过**：内核编译、DTB rw fstab、镜像打包均已验证；initramfs / rootfs / X11 行为需实机验证。
- 内核未开 DRM/KMS（原厂 4.4 无），GUI 走 fbdev + X11；Wayland 不可用。
- `usb0` 的 RNDIS 驱动在 Windows 上可能需要手动选 driver；Linux/Android 主机直接识别。
- 不装 KDE/GNOME（用户明确要 X11 轻量桌面）；Firefox ESR 在 3 GiB RAM 上首次启动较慢。
- `system` 分区 5 GiB 是原厂固定大小；rootfs 目前约 1–2 GiB，剩余空间可用（`/` 可写）。
- 第一次从 Android 的 FBE `userdata` 切到 Debian 不挂 userdata，因此不会触发加密问题；但若手动挂载
  userdata 需要注意它仍是加密/FBE 的（未解密），不要当普通 ext4 挂。
