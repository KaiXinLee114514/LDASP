# LDASP Debian 底层（Mi 6 / sagit）

> 目标：让小米 6 真正跑 **Debian（systemd）** —— **LDASP 2.0 桌面**：LightDM 自动登录 → **XFCE + LDASP Launcher**，
> Linux（DEB）应用与 Android（APK）应用共存（APK 运行时 M2 接入中）；同时保留从 `boot-debian.img` 启动的能力。
> 不是 KDE，也不是 GNOME；刷回 Android 只需重新刷 LDASP Android 的 `system.img` / `boot` / `vendor`（见文末「回滚」）。
>
> 状态：**LDASP 2.0 M1 已重建完成（2027-01-02 14:21）**：rootfs 540 包 / 1.8 GiB，`system-debian.img` 已重建，
> 主机 Xvfb 冒烟 + chroot 检查通过，**等待 Mi 6 真机验证**。
> 旧版（openbox + xterm）镜像构建于 2027-01-02 08:31，发布在 Release `debian-20270102`，产物见下方「产物与校验」。

## 为什么走"Android 内核 + Debian rootfs"路线

- 内核照旧用 LineageOS 20 的 `xiaomi/msm8998` 4.4 内核（sagit 设备树、触摸/电源/显示/散热/基带
  都是现成的），只打开 Debian 需要的配置（`DEVTMPFS`、`FHANDLE`、`SYSVIPC`、cgroups、
  `VT`/`FRAMEBUFFER_CONSOLE`、`BINFMT_MISC`、USB configfs ACM+RNDIS 等），并修掉原厂 Android
  内核开启 `VT` 后暴露的两处编译问题。Android 侧需要的 `binder`/`ashmem`/`ION`、namespaces、
  cgroups、overlayfs 也都还在内核里（为 M2 的 Android 运行时留门）。
- `/system` 分区直接放 Debian arm64 rootfs（ext4，5 GiB），`/vendor` 仍挂 `cust` 分区（固件/WiFi），
  `persist` 挂 `/persist`。
- boot 镜像 = 新内核（含 rw `/system` 的 DTB fstab）+ 一个小 busybox initramfs：先拉起 USB
  gadget（`ttyGS0` 串口控制台 + RNDIS `usb0` 网卡），挂好 `/system`、`/vendor`、`/persist`，
  然后 `switch_root /sbin/init` 给 systemd。
- 用 initramfs 而不是直接内核 root= 的原因：Mi 6 的 USB gadget、vendor/persist 分区挂载和
  `/vendor/firmware` 的固件路径都需要在 root 挂载前后做最小化环境准备；busybox initramfs 只有 1 MB。

## LDASP 2.0 架构（M1）

```
boot-debian.img ──> systemd (PID 1)
                     ├── ldasp-usbnet.service   usb0 192.168.42.1 + dnsmasq + NAT
                     ├── ldasp-policyd.service  模拟权限服务（Unix socket + SQLite policy.db）
                     ├── NetworkManager / ssh / systemd-timesyncd
                     ├── getty@tty1 / ttyGS0     控制台自动登录 kai（兜底）
                     └── lightdm.service         自动登录 kai → XFCE
                                                    └── xfce4-session
                                                         ├── xfce4-panel（顶栏：应用菜单/任务/托盘/时钟/电源）
                                                         └── LDASP Launcher（/etc/xdg/autostart）
                                                               ├── LINUX 应用 · DEB  ← Gio.AppInfo (系统已装应用)
                                                               └── ANDROID 应用 · APK ← ~/apks 等目录（M2 接入运行时）
```

- **SELinux 已关闭**：Debian 启动 cmdline 带 `selinux=0`；内核不启用 AppArmor（`CONFIG_SECURITY_APPARMOR is not set`），
  实际安全边界是 Linux 普通 DAC（per-app UID 不再存在，因为 APK 还没跑起来）+ `ldasp-policyd` 的模拟策略。
- **策略是模拟的**：`ldasp-policyd` + `policy.db` 只是「一个服务 + 一个数据库」的应用启动检查/审计层，
  不冒充内核 MAC；默认放行（`default=allow`），预置 3 条规则（Firefox ESR、XFCE 终端放行，示例 APK 拒绝）。
- **systemd 直接作为 PID 1**：不引入自研 init 脚本；LightDM/XFCE/策略服务都是普通 systemd unit。
- **APK 运行时（M2）**：M1 先做入口与占位，`ldasp-apk-run` 会检查 `/run/ldasp-android/ready` 并转交
  `/usr/local/bin/ldasp-android-exec`；真正方案见 `docs/ANDROID-RUNTIME.md`（4.4 内核上的容器化/ART 可行性分析）。

## 内核改动（`patches/kernel-debian-support.patch`）

| 位置 | 改动 |
|---|---|
| `arch/arm64/configs/sagit_defconfig` | 追加 `DEVTMPFS(_MOUNT)`、`FHANDLE`、`SYSVIPC`、`POSIX_MQUEUE`、`AUTOFS4_FS`、`CGROUP_DEVICE`、`CGROUP_PIDS`、`DEVPTS_MULTIPLE_INSTANCES`、`PID_NS`/`IPC_NS`/`USER_NS`、`VT`/`VT_CONSOLE`/`HW_CONSOLE`/`VT_HW_CONSOLE_BINDING`/`DUMMY_CONSOLE`/`FRAMEBUFFER_CONSOLE`/`FRAMEBUFFER_CONSOLE_DETECT_PRIMARY`/`FONT_8x16`、`BINFMT_MISC`、`EXT4_FS_POSIX_ACL`、`SECURITY_SELINUX_BOOTPARAM`、`USB_CONFIGFS_ACM`、`USB_CONFIGFS_RNDIS`；关闭 `ANDROID_PARANOID_NETWORK`（Debian 普通用户连网必需）；关闭 `USB_CONFIGFS_F_GSI`/`USB_F_GSI`（`rndis.o` 被多模块共用会重复符号） |
| `drivers/video/console/dummycon.c` | 原厂文件在开 `VT` 后编译失败：`con_bmove` 的 `int f` 写成了 `intf`，`dummy_con` 里 3 个回调还是 `DUMMY` 占位 → 改成实际函数 `con_bmove`/`con_set_palette`/`con_scrolldelta` |
| `drivers/usb/gadget/function/rndis.c` | `rndis.o` 被 `usb_f_rndis`/`usb_f_gsi`/`usb_f_qcrndis` 共用（multi-used）时不定义 `KBUILD_MODNAME`，把两处 `module_param`/`MODULE_PARM_DESC` 包进 `#ifdef KBUILD_MODNAME` |

配合既有的 `rw-system-kernel-dts.patch`（DTB fstab `system` `rw,barrier=1,discard` / `fsmgr_flags "wait"`）。

内核里与 Android 运行时相关的既有配置（未改动）：`CONFIG_ANDROID_BINDER_IPC=y`、
`CONFIG_ANDROID_BINDER_DEVICES="binder,hwbinder,vndbinder"`、`CONFIG_ASHMEM=y`、`CONFIG_ION=y`/`ION_MSM=y`、
`CONFIG_NAMESPACES` + UTS/IPC/USER/PID/NET_NS、`CONFIG_CGROUPS`（FREEZER/PIDS/DEVICE/CPUACCT/SCHED）、
`CONFIG_OVERLAY_FS=y`、`CONFIG_FUSE_FS=y`、`CONFIG_SECCOMP_FILTER=y`、`CONFIG_BINFMT_MISC=y`、`CONFIG_UHID=y`。
**没有**：`CONFIG_DRM`（无 KMS）、`CONFIG_ANDROID_BINDERFS`（4.4 无）、`CONFIG_MEMFD_CREATE`、`CONFIG_SECURITY_APPARMOR`。

内核编译/打包（`debian/scripts/build_kernel.sh`）：

```bash
source build/envsetup.sh && lunch lk_sagit-userdebug && export LINEAGE_BUILD=sagit
m bootimage -j8        # 产出 out/target/product/sagit/{boot.img,obj/KERNEL_OBJ/.../Image.gz-dtb}
```

## Debian rootfs（`debian/scripts/build_debian_rootfs.sh`，LDASP 2.0）

- `debootstrap --arch=arm64 --variant=minbase --foreign` Debian **trixie**（arm64，qemu-user 二阶段），
  国内源 aliyun；之后 `--no-install-recommends` 安装：
  - 系统：systemd/systemd-sysv/udev/dbus/dbus-x11/kmod、util-linux、openssh-server、sudo、locales（en_US.UTF-8 + zh_CN.UTF-8）、tzdata（Asia/Shanghai）、polkitd
  - 网络：NetworkManager、wpa_supplicant、iw、rfkill、dnsmasq-base、nftables、iproute2、ethtool、curl/wget/git/rsync
  - 显示/桌面：**Xorg + xserver-xorg-video-fbdev + libinput/evdev + xinit + LightDM + lightdm-gtk-greeter +
    XFCE（xfce4、xfce4-terminal、thunar、xfce4-appfinder、xfce4-taskmanager）+ elementary-xfce-icon-theme +
    adwaita-icon-theme + fonts-noto-cjk + python3-gi + gir1.2-gtk-3.0 + firefox-esr**（不装 KDE/GNOME，省空间省内存；
    `xserver-xorg-legacy` + `/etc/X11/Xwrapper.config` 保留 `startx` 兜底）；旧版 openbox/xterm 已移除
  - 开发：gcc/g++/make/libc6-dev/python3/python3-venv/pkg-config、vim/nano/less/screen/htop
- 用户：`kai` / 密码 `ldasp`（sudo NOPASSWD；root 锁定）；主机名 `ldasp`；`/etc/fstab`：`LABEL=ldasp-system /` + `tmpfs /tmp`（root 由 initramfs 先挂好）。
- 自动登录：`getty@tty1` → `kai`（`--noclear`）；`serial-getty@ttyGS0` → `kai`（USB 串口控制台）；
  LightDM 自动登录 `kai`（`/etc/lightdm/lightdm.conf.d/50-ldasp.conf`，`user-session=ldasp-xfce`、`autologin-session=ldasp-xfce`）。
- `debian/overlay/` 在 rootfs 构建第 [5] 步整体拷入 `/`，包含：
  - `/usr/local/bin/ldasp-launcher`（GTK3 Python 3 桌面启动器）
  - `/usr/local/bin/ldasp-policyd`（策略服务）、`/usr/local/bin/policyctl`（策略 CLI）、`/usr/local/bin/ldasp-apk-run`（APK 启动占位）
  - `/etc/systemd/system/ldasp-policyd.service`
  - `/usr/share/xsessions/ldasp-xfce.desktop`（`Exec=startxfce4`）
  - `/usr/share/applications/ldasp-launcher.desktop`、`/etc/xdg/autostart/ldasp-launcher.desktop`
  - `/home/kai/.config/xfce4/xfconf/xfce-perchannel-xml/{xsettings,xfce4-panel,xfwm4}.xml`（深色面板/中文字体/顶栏布局）
  - `/home/kai/apks/README.txt`（APK 投放目录说明）
- 构建脚本第 [5] 步还会：写 `.xinitrc`（`exec startxfce4`）、建 `/home/kai/apks` 与 `/var/lib/ldasp`、
  `chroot ... ldasp-policyd --init-only --db /var/lib/ldasp/policy.db` 生成预置策略库、写 `.bashrc` 别名
  （`launcher`、`apps`、`startx`/`x`）、更新 `/etc/issue`、`systemctl enable ... ldasp-policyd.service lightdm.service`。
- Xorg：`/etc/X11/xorg.conf.d/20-ldasp-fbdev.conf` —— `Driver "fbdev"`、`Option "fbdev" "/dev/fb0"`；
  内核 4.4 的 `FB_MSM` 提供 `/dev/fb0`（无 DRM/KMS，因此 Wayland 不可用，走 X11 + 软件渲染）。
- 固件：rootfs 里 `/usr/lib/firmware -> /vendor/firmware`（trixie merged-usr，`/lib` 是 `usr/lib` 软链），
  `/vendor` 来自 cust 分区，WiFi 固件（`/vendor/firmware/wlan/...`）随 vendor.img 提供。

### 桌面：XFCE + LDASP Launcher

- LightDM 自动登录 `kai` 后启动 `ldasp-xfce` 会话（`startxfce4`）；`/etc/xdg/autostart/ldasp-launcher.desktop`
  以 `Exec=/usr/local/bin/ldasp-launcher` 在 XFCE 会话里自动拉起启动器；应用菜单里也有「LDASP Launcher」。
- XFCE 默认配置（`xfconf` 通道 XML）：`Adwaita` 主题、`elementary Xfce dark` 图标、`Noto Sans CJK SC 14`
  界面字体、顶栏 56px（应用菜单 + 任务列表 + 托盘 + 时钟 + 电源/注销）；窗口管理器标题栏 `Noto Sans CJK SC Bold 13`。
- **LDASP Launcher**（`/usr/local/bin/ldasp-launcher`，GTK3 + PyGObject，无额外第三方依赖）：
  - 顶部：`LDASP / Linux Desktop · APK + DEB` 品牌、实时时钟/日期、搜索框（回车启动第一个匹配）、`刷新`、`桌面`（隐藏，Esc 同效）
  - `LINUX 应用 · DEB`：枚举系统已注册桌面应用（`Gio.AppInfo.get_all()`），按名称排序；点击经策略检查后启动
  - `ANDROID 应用 · APK`：扫描 `~/apks`、`~/APK`、`/sdcard/apks`、`/sdcard/APK`、`/data/linux/apks`、`/var/lib/ldasp/apks`
    （以及环境变量 `LDASP_APK_DIRS` 冒号分隔目录）里的 `*.apk`；点击经策略检查后调用 `ldasp-apk-run`
  - 底部状态栏：`policyctl status` 的策略服务状态 + `/run/ldasp-android/ready` 的 APK 运行时状态 + 应用计数
  - 所有启动都先执行 `policyctl check <deb:ID|apk:NAME> <launch|apk.launch>`；`policyd` 不在线时 fail-open（放行，底部提示未运行）
- 主机 Xvfb 冒烟截图（1080×1920，环境：`env -u WAYLAND_DISPLAY GDK_BACKEND=x11 xvfb-run -a -s "-screen 0 1080x1920x24" ...`）：
  208 个 DEB 应用 + 2 个测试 APK 正常列出；策略服务运行/未运行两种状态都验证过；点击与真实启动在真机上验证。

### 策略服务与数据库（模拟层）

- `ldasp-policyd`（`/usr/local/bin/ldasp-policyd`，Python 3 标准库，无第三方依赖）：
  - Unix socket：默认 `/run/ldasp/policy.sock`（权限 0666；可用 `LDASP_POLICY_SOCKET` / `--socket` 覆盖）
  - SQLite：默认 `/var/lib/ldasp/policy.db`（`LDASP_POLICY_DB` / `--db` 覆盖）；表 `meta`/`rules`/`events`
  - 协议：JSON Lines（一行一请求/响应）；命令：`check`、`status`、`rules`、`log`、`add_rule`、`del_rule`、`set_default`
  - 语义：按 `(app_id, action)` 精确匹配规则 → 无规则走 `default`（`allow`）→ 每次检查写入 `events` 审计；
    `--init-only` 初始化/补种后退出（不监听 socket）
  - 预置规则：`deb:firefox-esr.desktop launch allow`、`deb:xfce4-terminal.desktop launch allow`、
    `apk:com.example.demo apk.launch deny`（示例；`policyctl forget` 可删）
  - `--no-seed` 不写预置规则；`SIGTERM/SIGINT` 干净退出
- `policyctl`（`/usr/local/bin/policyctl`）：`status`、`check <app_id> <action>`（`ALLOW`/`DENY`，返回码 0/1）、
  `allow`/`deny <app_id> <action> [note]`、`forget <rule#>`、`rules`、`log [N]`、`default <allow|deny>`；
  `policyd` 不在线时 `status` 打印 `policy service offline`（rc=2），`check` 默认放行并返回 0（fail-open）。
- systemd：`ldasp-policyd.service`（`Type=simple`、`Restart=always`、`RuntimeDirectory=ldasp`、`StateDirectory=ldasp`，
  `WantedBy=multi-user.target`）；rootfs 中已 `systemctl enable`。
- 常用命令：
  ```bash
  systemctl status ldasp-policyd
  policyctl status
  policyctl rules
  policyctl log 20
  policyctl deny apk:com.example.evil apk.launch "测试拒绝"
  ```
- 边界（用户明确「能跑就行、不在乎安全」）：这是应用启动策略的**模拟实现**，不是内核 MAC；关闭 SELinux 后
  Debian 侧就是普通 Linux 权限模型 + 这个服务/数据库；真要做强制访问控制需另开 AppArmor/SELinux 议题。

### APK 共存入口（M1 占位）

- APK 放到 `~/apks`（或其他扫描目录）→ Launcher「ANDROID 应用 · APK」列出 → 点击：
  1. `policyctl check apk:<name> apk.launch`
  2. 调 `/usr/local/bin/ldasp-apk-run <path.apk>`
- `ldasp-apk-run`：若 `/run/ldasp-android/ready` 存在且 `/usr/local/bin/ldasp-android-exec` 可执行，则
  `exec /usr/local/bin/ldasp-android-exec <apk>`；否则打印
  `LDASP-APK: Android runtime is not attached yet (M2 placeholder).` 并返回 3；Launcher 检测到失败会弹提示。
- M2 的 Android 运行时路线与 4.4 内核限制见 [`docs/ANDROID-RUNTIME.md`](ANDROID-RUNTIME.md)。

## 构建命令

```bash
# 1) 重建 Debian rootfs（会清空 /home/kai/ldasp-debian/rootfs；约 20–30 分钟，需 root）
sudo debian/scripts/build_debian_rootfs.sh
# 2) 常规收尾（属主/setuid、固件软链、fstab、xserver-xorg-legacy）
sudo debian/scripts/post_rootfs_fixes.sh
# 3) 打包 5 GiB ext4 system 镜像（ext4 特性避开 4.4 内核不认识的项）
debian/scripts/build_systemimage.sh
# 4) 重新打 boot 镜像（内核 Image.gz-dtb + initramfs）
debian/scripts/build_bootimage.sh
```

> `build_debian_rootfs.sh` 会自动拷入 `debian/overlay/` 并生成 `/var/lib/ldasp/policy.db`；
> `build_systemimage.sh` 结尾会做关键文件 sanity 检查（launcher/policyd/policyctl/lightdm/xfce/unit/policy.db 等），
> 缺任一必需文件会失败退出。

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
关掉 SELinux（Debian 用户态没有 Android sepolicy；LDASP 2.0 的策略由 `ldasp-policyd` 模拟）。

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
   随后 systemd 启动，LightDM 自动登录 `kai`，几秒后进入 **XFCE 桌面 + LDASP Launcher**；
   tty1 / ttyGS0 仍自动登录 `kai` 作为控制台兜底（`startx` 也可手动起 XFCE）。
4. USB 连接电脑：出现 RNDIS 网卡（主机拿 192.168.42.100-200），`ssh kai@192.168.42.1`（密码 `ldasp`）；
   也可用串口终端 `/dev/ttyGS0`（115200）直接看 ttyGS0 登录。
5. 若卡住/黑屏：串口或 `adb` 不可用时会落到 emergency shell（ttyGS0）；重进 fastboot 重新刷。
   桌面起不来时先看 `systemctl status lightdm ldasp-policyd` 与 `journalctl -b -u lightdm`；可从 tty1 手动 `startx`。

## 产物与校验

### 旧版（openbox + xterm，2027-01-02 08:31）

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

### LDASP 2.0 M1（XFCE + Launcher + 策略服务，2027-01-02 14:21）

本地目录 `/home/kai/lkandroid/release/ldasp-debian-2.0-m1-20270102-sagit/`（GitHub Release 标签 `debian-2.0-m1-20270102`）：

| 文件 | 大小 | SHA256 |
|---|---|---|
| `boot-debian.img`（未改动） | 15,912,960 B | `c6e3905ac75d704eb20f5ca6f74edd5d8e8ed58f68686135af9eda133f35828d` |
| `system-debian.img`（新，sparse，展开 5 GiB） | 1,781,840,660 B | `711f8ac4869702b664779886ece7ea515a9ab39c307204003e8a4712e300e427` |
| `vendor.img`（未改动） | 378,593,512 B | `923f9d4509796317bdcd97d626e35544344241214e48304b0b9ca602d2189107` |

- rootfs：540 个包，1.8 GiB（`rootfs-build.log` / `rootfs-packages.txt` 在 `/home/kai/ldasp-debian/logs/`）。
- 镜像内容校验（`debugfs` + `e2fsck -fn`）：`/sbin/init -> ../lib/systemd/systemd`、`/usr/bin/sudo`(4755 root)、
  `/etc/shadow`(640 root:shadow)、`/usr/lib/xorg/Xorg.wrap`(6755)、`/usr/lib/firmware -> /vendor/firmware`、
  `/etc/systemd/system/display-manager.service -> /lib/systemd/system/lightdm.service`、
  `/etc/systemd/system/multi-user.target.wants/ldasp-policyd.service`、`/var/lib/ldasp/policy.db`(已 seed 3 条规则)、
  `/usr/local/bin/{ldasp-launcher,ldasp-policyd,policyctl,ldasp-apk-run}`(755 root:root)、
  `/etc/lightdm/lightdm.conf.d/50-ldasp.conf`（autologin kai / ldasp-xfce）、`/home/kai/.config/xfce4/...` 默认配置、
  `/home/kai/apks/README.txt`；`build_systemimage.sh` 的 28 项关键文件 sanity 检查全部 OK。
- 主机验证：chroot 下 `import gi` + Gtk/Gdk/Pango 导入 OK、`ldasp-policyd --init-only` OK、launcher/policyd/policyctl
  `py_compile` OK、`systemctl is-enabled` 显示 `ldasp-policyd`/`lightdm`/`ssh`/`NetworkManager` 均 enabled；
  launcher 在主机 Xvfb（1080×1920，`GDK_BACKEND=x11`）冒烟渲染 208 个 DEB 应用 + 2 个测试 APK，
  策略运行/离线两种状态、按钮/网格/状态栏正常（截图验证）。
- 校验文件：同目录 `SHA256SUMS` / `MD5SUMS`。
- 真机验证项：LightDM 自动登录 → XFCE 面板/桌面/Launcher 显示；`policyctl status/rules/log`；`~/apks` 测试 APK 出现在
  Launcher 且点击弹「未接入（占位）」；tty1/ttyGS0 登录；`usb0` RNDIS + SSH；`systemctl status ldasp-policyd lightdm`。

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

## 已知风险 / 待真机确认

- **LDASP 2.0 M1 尚未在真机跑过**：Launcher/策略服务在主机 Xvfb 上冒烟通过（1080×1920 截图），chroot 检查通过；
  LightDM/XFCE 在 fbdev 上的行为、触摸/输入设备（libinput/evdev）、启动耗时需实机验证。
- 桌面走 X11 + fbdev 软件渲染（无 DRM/KMS，Wayland 不可用）；XFCE + Firefox ESR 在 3 GiB RAM 上首次启动较慢。
- LightDM 自动登录失败时：tty1 自动登录 `kai`，可 `startx` 手动起 XFCE；`systemctl status lightdm`、`journalctl -b -u lightdm` 排查。
- APK 运行时（M2）还没接入：Launcher 能列出 APK，点击只会弹「未接入（占位）」；`docs/ANDROID-RUNTIME.md` 为方案分析。
- `ldasp-policyd` 是模拟策略服务，不是内核强制访问控制；`selinux=0` 后 Debian 侧就是普通 Linux 权限模型。
- `usb0` 的 RNDIS 驱动在 Windows 上可能需要手动选 driver；Linux/Android 主机直接识别。
- `system` 分区 5 GiB 是原厂固定大小；XFCE 版 rootfs 预计比 openbox 版大（约 1.5–2 GiB），剩余空间可用（`/` 可写）。
- 第一次从 Android 的 FBE `userdata` 切到 Debian 不挂 userdata，因此不会触发加密问题；但若手动挂载
  userdata 需要注意它仍是加密/FBE 的（未解密），不要当普通 ext4 挂。
