<p align="center">
  <img src="docs/assets/ldasp-for-mi6.png" alt="LDASP For Mi 6 — Linux-distributed Android System Project For Mi6" width="100%">
</p>

# LDASP

**Linux-distributed Android System Project** — **LDASP for Mi 6**：给小米 6 (sagit) 用的 Android 13 (LineageOS 20) 定制 ROM：
保留完整 Android 生态（APK 照装、相机/通话/传感器照用），同时把 Linux 终端体验塞进系统：
可写 `/system`、自带终端 App（root 一键切换）、预装 GNU 工具链与 Debian arm64 chroot、Magisk root。

> **命名**：项目最初叫 **LKAndroid**（LK = Linux Kernel，即 Linux Kernel Android），想表达「Android 本身就是一个 Linux 发行版」；后来定名 **LDASP** = **Linux-distributed Android System Project**，这个 Mi 6 分支即 **LDASP for Mi 6**。为了不破坏已经跑起来的构建和刷机脚本，源码里的内部标识符（`vendor/lkandroid`、`lk_sagit`、`LkTerminal`、`lklinux` 等）保留历史命名；旧 GitHub 仓库地址 `LKAndroid` 会自动 301 重定向到 `LDASP`。

## 特性

- **Base**: LineageOS 20 (Android 13, AOSP `android-13.0.0_r75`) for `sagit` / `msm8998`
- **可写 /system**: ext4 根分区 + 关闭 AVB/verity，无动态分区/super，system 挂载为 `rw`（修改重启后保持）
- **LkTerminal**: 内置终端 App（libvterm 渲染 + PTY），顶部工具栏含 **ROOT / Esc / Tab / Ctrl-C / Ctrl-D / 方向键 / 键盘**；
  ROOT 按钮直接 `su`，root 后可用 `vi`/`nano` 改 `/system` 文件
- **预装工具**: `/system/bin/lkbusybox`（静态 busybox，含 tar/gzip/chroot/mount/vi/sh 等）
- **Debian arm64 chroot**: `/system/bin/lklinux` 首次运行把压缩包解到 `/data/linux`，进去就是 bash + git + gcc + python3 + vim + curl + wget（完整 Debian trixie userland，可 apt）
- **Magisk**: 内置 Magisk v31.1 root（boot.img 已打补丁，附 Magisk App）
- **无 GApps**（如需可自行刷入 MindTheGapps for Android 13 arm64）

## Debian 底层（Mi 6）— 2027-01 主线：LDASP 2.0

同一个内核 + 同一台 Mi 6，也能直接跑**真正的 Debian**（systemd 启动）。**LDASP 2.0** 的目标是把 Debian 桌面做成
真正的 Linux 宿主桌面：**LightDM 自动登录 → XFCE + LDASP Launcher**，DEB 应用与 Android APK 共存
（APK 运行时在 M2 接入，M1 已做 Launcher 入口与策略服务）。不装 KDE/GNOME：

- **桌面**：LightDM 自动登录 `kai` → XFCE（顶栏面板 + 文件管理器 + 终端 + Firefox ESR，中文字体 Noto Sans CJK），
  `ldasp-launcher` 自动启动，列出系统 DEB 应用与 `~/apks` 等目录里的 APK；旧版 openbox/xterm 已移除
- **模拟权限服务**：`ldasp-policyd` + SQLite `policy.db` + `policyctl`（systemd 服务；默认放行，预置示例规则，
  记录审计日志；只做应用启动检查/模拟，不冒充内核 MAC）；SELinux 关闭（cmdline `selinux=0`），
  Debian 侧即普通 Linux 权限模型 + 本服务（用户明确：能跑优先，不在乎安全）
- **APK 入口**：Launcher 点击 APK → 策略检查 → `ldasp-apk-run`（M2 占位，等 Android 运行时接入后接管；
  方案分析见 [`docs/ANDROID-RUNTIME.md`](docs/ANDROID-RUNTIME.md)）
- 新内核：原 LineageOS 20 `msm8998` 4.4 内核 + Debian 配置（`DEVTMPFS`、`FHANDLE`、`SYSVIPC`、cgroups、`VT`/`FRAMEBUFFER_CONSOLE`、`BINFMT_MISC`、USB configfs ACM+RNDIS 等），见 `patches/kernel-debian-support.patch`
- 1 MB busybox initramfs：拉起 USB gadget（`ttyGS0` 串口控制台 + RNDIS `usb0` 网卡），挂 `system`/`cust`/`persist`，`switch_root` 给 systemd
- Debian trixie arm64 rootfs 装在 5 GiB `system` 分区（ext4），`/vendor` 复用 `cust` 分区（WiFi 固件等）
- 开箱即用：LightDM 自动登录进入 XFCE + Launcher；tty1 / USB 串口也自动登录 `kai` 兜底（`startx` 可手动起 XFCE）；
  `192.168.42.1` 起 dnsmasq+NAT，主机 USB 网卡直接 `ssh kai@192.168.42.1`

设计、构建、刷机、策略服务与回滚步骤见 **[docs/DEBIAN.md](docs/DEBIAN.md)**；APK/Android 运行时路线见
**[docs/ANDROID-RUNTIME.md](docs/ANDROID-RUNTIME.md)**；脚本在 `debian/`。
旧版（openbox）镜像（2027-01-02 08:31）仍可在 `release/ldasp-debian-20270102-sagit/`（Release `debian-20270102`）找到；
**LDASP 2.0 M1 的 XFCE 版镜像已完成重建**（2027-01-02 14:21，`boot-debian.img` 未变，新 `system-debian.img` 1.78 GB /
sha256 `711f8ac4…`，rootfs 540 包 / 1.8 GiB；产物在 `release/ldasp-debian-2.0-m1-20270102-sagit/`，Release 标签 `debian-2.0-m1-20270102`，
校验和见 docs/DEBIAN.md）。


## 目录

```
vendor/lkandroid/        放进 AOSP 源码树的 vendor 目录（产品定义 + LkTerminal + 脚本）
manifest/lk_sagit.xml    repo local manifest（sagit 设备树/内核/vendor）
scripts/                 构建与打补丁脚本
patches/                 对设备树 / 内核的修改（rw /system、kernel-debian-support 等）
debian/                  Debian 底层构建脚本（内核/initramfs/boot/rootfs/system 镜像）
docs/BUILD.md            从零构建步骤（约 2–4 小时，~120GB 磁盘）
docs/DEVICE.md           刷机 / 分区 / 回滚说明
docs/DEBIAN.md           Debian 底层（LDASP 2.0）：内核配置、initramfs、rootfs、XFCE + Launcher、策略服务与刷机
docs/ANDROID-RUNTIME.md  APK / Android 运行时路线（M2 预研：容器、4.4 内核限制、图形转发）
```

## 快速开始（刷机）

> 需要已解锁 Bootloader 的小米 6（sagit），电脑装好 fastboot/adb。

1. 下载 Releases 里的 `ldasp-20.0-*-sagit.zip`、`magisk-boot.img`（和 `recovery.img`；zip 里也带了一份 recovery.img / boot.img）。
2. 手机进 fastboot：`adb reboot bootloader`（或关机按住 音量下+电源）。
3. 刷 recovery：`fastboot flash recovery recovery.img`，然后进 recovery（`fastboot reboot recovery`；若进不去就关机按 音量上+电源）。
4. 在 recovery 里 **Wipe → Format data**（从 MIUI/其它 ROM 过来必须；会清空数据），再 `adb sideload ldasp-20.0-20270102-sagit.zip`（recovery 里选 Apply update → Apply from ADB）。
   - 也可以不用 recovery：解包构建产物里的 `system.img` / `vendor.img`（它们是 sparse 镜像）直接 `fastboot flash system system.img && fastboot flash cust vendor.img`（sagit 的 vendor 分区 GPT 名叫 `cust`），再刷 boot；但从 MIUI 过来仍需先 `fastboot -w` 清 userdata。
5. **zip 里的 boot.img 是原版（未 root）**；sideload 完成后重进 fastboot 刷 Magisk 补丁 boot：
   `fastboot flash boot magisk-boot.img`，然后 `fastboot reboot`。
6. 首次开机 5–10 分钟；进系统后应用列表找到 **LkTerminal**，打开 → 点 **ROOT** → 显示 `#` 即 root 成功。
7. 终端里输入 `su -c lklinux` 进入 Debian；或 `su -c 'vi /system/build.prop'` 直接改系统。

> ⚠️ 首次刷机前请用 TWRP/官方工具备份好 `persist`、`modem` 等分区，并确认手机无小米账号锁。

## 校验

每个 Release 都会附带 `SHA256SUMS` 与 `MD5SUMS`（标准 `sha256sum` / `md5sum` 格式）。下载后先校验再刷：

```bash
sha256sum -c SHA256SUMS     # 推荐
md5sum -c MD5SUMS           # 兼容老工具（MD5 已不安全）
```

源码构建用到的二进制输入（lkbusybox、Magisk APK、lklinux.tar.gz）的校验和固定在 [`checksums/`](checksums/README.md)：

```bash
sha256sum -c checksums/SHA256SUMS
```

自己打包时可用 `./scripts/make_checksums.sh <目录>` 生成这两个清单；`scripts/build.sh` 收尾会自动生成到 `release/`。

## 构建

见 [docs/BUILD.md](docs/BUILD.md)。摘要：

```bash
./scripts/setup_repo.sh ~/lkandroid/los20      # 装依赖 + repo init + sync（~40GB 源码，长）
./scripts/fetch_magisk.sh                      # 下载 Magisk v31.1 APK
# 复制 vendor/lkandroid 到 los20/vendor/，应用 patches/
./scripts/build.sh ~/lkandroid/los20           # 编译（lunch lk_sagit-userdebug; m -j8）
./scripts/verify_build.sh                      # 不开机检查产物（DTB fstab rw、system 预装文件、vendor fstab）
```

## 设计

- **为什么不用 Magisk 模块 + 只读 system？** 本项目的目标之一是真正的 `/system` 可写：直接改
  `/system/etc/hosts`、`build.prop`、`init.*.rc`、预装 ELF/APK 都持久生效，而不是 overlay；
  ext4 + 关 AVB 后 system 本身就是可写 ext4，只需要把挂载参数从 `ro` 改成 `rw`。
- **终端 App** 基于 AOSP Terminal 的 Java/JNI 代码与 libvterm 0.3.3（Debian 打包源），
  去掉 ViewPager/服务，改为单 Activity + 工具栏，并新增 `sendRaw` 给 PTY 发原始字节（`su\r`、Ctrl-C 等）。
- **Linux 用户态**：Android 侧只放一个静态 busybox 与 rootfs 压缩包；Debian 解压到 `/data/linux`
  （不是 /system，避免撑爆 5GB system 分区），用 `chroot` + 绑定 /dev /proc /sys /sdcard /system。
- **为什么 Mi 6？** 骁龙 835、6GB RAM、64/128GB，LineageOS 20 官方支持，且 bootloader 可解、TWRP 成熟。

## 状态

- [x] 首次构建完成 — 2027-01-02 01:26（Debian 13 x86_64 主机，`m -j8` 03:46:10，121,516 个构建动作，`lk_sagit-userdebug`）
- [ ] 真机验证（待刷入 Mi 6；验证项：开机、LkTerminal、`/system` rw 重启保持、Magisk root、`lklinux` chroot、相机/通话/传感器）
- [x] 镜像产出 — `release/` 目录（GitHub Release 见仓库 Releases 页）
- [x] Debian 底层镜像构建完成（openbox 版）— 2027-01-02 08:31（`boot-debian.img`、`system-debian.img` 1.5G、`vendor.img`；rootfs 485 包 / 1.5G；内核 31s 重编通过）
- [x] LDASP 2.0 M1：systemd + LightDM + XFCE + LDASP Launcher + `ldasp-policyd`/`policy.db`/`policyctl` + APK 入口占位 — 2027-01-02 14:21 镜像重建完成（rootfs 540 包 / 1.8 GiB；主机 Xvfb 冒烟 + chroot 检查通过；产物在 `release/ldasp-debian-2.0-m1-20270102-sagit/`，Release 标签 `debian-2.0-m1-20270102`）
- [ ] LDASP 2.0 M1 真机验证（待 Mi 6：LightDM/XFCE、Launcher、策略服务、USB RNDIS 网络与 SSH）
- [ ] LDASP 2.0 M2：Android 运行时 / APK 容器接入（先看 `docs/ANDROID-RUNTIME.md` 的 4.4 内核 spike 结果）
- [ ] Debian 底层真机验证（待 Mi 6：内核启动、initramfs、systemd、X11/XFCE、USB RNDIS 网络与 SSH）

### 本次构建产物（2027-01-02，LineageOS 20 / Android 13，userdebug）

| 文件 | 大小 | SHA256 |
|---|---|---|
| `ldasp-20.0-20270102-sagit.zip` | 1,140,060,970 B | `f2e3b1a66770f34d07202644a8904e81189bf8be190afcdcd774703c28980f16` |
| `magisk-boot.img` | 16,101,376 B | `7640bfbd41cbe655f86ea107b16c000cb323236aca5f05bab249d6cab1e79d75` |
| `recovery.img` | 26,157,056 B | 见 `release/SHA256SUMS` |

构建时已核验：
- boot.img 的 DTB fstab 中 `system` 与 `vendor(/cust)` 均为 `mnt_flags = rw,barrier=1,discard`、`fsmgr_flags = wait`（`magiskboot dtb kernel_dtb print` 三个 dtb 全部生效）
- `system.img` 为 ext4（无 `shared_blocks`），内部已确认包含 `/system/bin/lkbusybox`(1,980,608B)、`/system/bin/lklinux`(2,393B)、`/system/linux/lklinux.tar.gz`(219,064,891B)、`/system/etc/lkandroid/Magisk-v31.1.apk`(10,679,283B)、`/system/app/LkTerminal/LkTerminal.apk`(33,251B)、`/system/lib64/libjni_terminal.so`(88,128B)
- `vendor.img` 的 `/vendor/etc/fstab.qcom` 中 system/cust 为 `rw,barrier=1`；`/vendor/etc/init/hw/init.target.rc` 走 `mount_all /vendor/etc/fstab.qcom`
- `magisk-boot.img` 由 `magiskboot` x86_64 主机端打补丁（Magisk v31.1）：ramdisk 含 `init`(magiskinit, aarch64 static)、`overlay.d/sbin/{magisk.xz,init-ld.xz}`、`.backup/.magisk` = `KEEPVERITY=false KEEPFORCEENCRYPT=false RECOVERYMODE=false VENDORBOOT=false PREINITDEVICE=cache SHA1=3cb7917f...`
- 未做真机启动验证（等手机连上后刷入）

## License

LDASP 项目自己原创的代码、脚本、补丁、配置与文档采用 **MITNC-1.0（MIT + NO CLAUDE License 1.0）**，全文见 [`LICENSE`](LICENSE)。

- 它沿用 MIT 的宽松授权（可自由使用、修改、分发、销售），但**明确把 Anthropic 及其关联方排除在授权范围之外**（Claude、Claude Code、ClaudeBot 等不得用于访问、训练、评测、蒸馏本项目作品）。
- 这是 **source-available（源代码可用）许可证，不是 OSI 认证的开源许可证**（因排除特定主体）。
- 协议模板来自 [the-shop/mitnc](https://github.com/the-shop/mitnc)（MITNC-1.0，Copyright (c) 2026 The Shop），按其使用说明替换版权行。

**第三方组件保留各自许可证**（详见 [`NOTICE`](NOTICE)）：

- LineageOS / AOSP：Apache-2.0；LkTerminal 的 Java/JNI 源码派生自 AOSP `packages/apps/Terminal`，这些衍生部分仍按 Apache-2.0 提供。
- libvterm：MIT；Magisk：GPLv3；Debian GNU/Linux：各自许可证；BusyBox：GPLv2。
- 本仓库不重新授权上述第三方代码，仅对 LDASP 原创部分适用 MITNC-1.0。

#本仓库不可用于Anthropic 及其合作伙伴 产品(例如Claude ClaudeBot ClaudeCode等) 不授权于任何Anthropic有关第一或第二方合作伙伴
