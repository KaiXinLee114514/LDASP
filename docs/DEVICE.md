# 真机刷机说明（小米 6 / sagit）

> 刷机有风险。首次操作前请确认：Bootloader 已解锁、手机无小米账号锁、已备份 `persist` / `modem` 分区。
> 本 ROM 会 **格式化 userdata**（首次从 MIUI 或其他 ROM 切换时必须），请先备份照片/数据。

## 设备

| 项目 | 参数 |
|---|---|
| 机型 | 小米 6（sagit） |
| SoC | 高通骁龙 835 (msm8998) |
| RAM / ROM | 6GB / 64GB 或 128GB（UFS） |
| 分区 | 非动态分区（无 super），`system` 5GB、`vendor` 832MB、`boot` 64MB、`cust`、`cache`、`userdata`、`recovery`、`persist`、`modem` 等 |
| 内核 | 4.4.x（LineageOS 20 官方支持） |
| 屏幕 | 5.15" 1080p LCD |

## 前置：备份（重要）

在 TWRP 里备份（至少 `boot`、`persist`、`modem`、`efs`/`cust`）到 SD 卡或 U 盘，或：

```bash
# 已有 root 的旧系统里（或用 TWRP 的 adb shell）
adb shell su -c 'dd if=/dev/block/bootdevice/by-name/persist of=/sdcard/persist.img'
adb shell su -c 'dd if=/dev/block/bootdevice/by-name/modem of=/sdcard/modem.img'
```

没有 `persist`/`modem` 备份的话，尽量别动这两个分区。

## 刷机（推荐：LineageOS recovery + sideload）

1. 电脑装好 `adb fastboot`：
   ```bash
   sudo apt-get install -y android-tools-adb android-tools-fastboot
   ```
2. 手机进 bootloader：
   ```bash
   adb reboot bootloader        # 或关机后按住 音量下 + 电源
   ```
3. 刷 recovery（用构建产物里的 `recovery.img`（或从 ROM zip 里 `unzip` 出来））。
   ```bash
   fastboot flash recovery recovery.img
   fastboot reboot recovery     # 或 fastboot reboot 后按 音量上+电源 进 recovery
   ```
4. 进 recovery 后 **Wipe → Format data**（会清空 userdata；从 MIUI 过来必须做），然后回主菜单：
   ```bash
   adb sideload ldasp-20.0-*-sagit.zip
   ```
   `LDASP` 的 zip 会刷入 system/vendor/boot 等；完成后自动重启或手动选 Reboot。
5. 刷 Magisk 补丁 boot：
   ```bash
   adb reboot bootloader
   fastboot flash boot magisk-boot.img
   fastboot reboot
   ```
6. 首次开机 5–10 分钟（首次启动较长，耐心等）。进系统后设置向导可跳过联网。

> 也可以不用 recovery，直接把 zip 里的 `system.new.dat.br` 转 `system.img` 后 `fastboot flash system system.img`，
> 但 `LDASP` 的 full zip 用 sideload 最省事。注意 vendor 镜像刷到 `cust` 分区：`fastboot flash cust vendor.img`。

## 首次开机检查

```adb shell
mount | grep ' /system '        # 期望: ... ext4 (rw,seclabel,barrier=1,...)
su -c 'touch /system/lk_test'   # 用 LkTerminal 的 ROOT 按钮取得 su 后执行
su -c 'ls -l /system/lk_test'  # 存在
adb reboot ; # 重启后仍在 → /system 可写持久生效
```

打开 **LkTerminal**：

1. 工具栏按钮：**ROOT**（发送 `su`）、**ESC**、**TAB**、**^C**、**^D**、方向键、**键盘**（弹出/收起软键盘）。
2. 点 **ROOT**，Magisk 弹窗点「允许」（若没有 Magisk Manager，先装 `/system/etc/lkandroid/Magisk-v31.1.apk`）。
3. root 后：
   ```bash
   lklinux                 # 进入 Debian 13 arm64 chroot（首次解压 ~1-2 分钟）
   # 里面：bash git gcc g++ make python3 curl wget vim less zip ...
   exit                    # 返回 Android shell
   ```
4. 在 Debian 里 `/sdcard` 与 `/system` 已挂好；apt 可用（走手机网络）。

## 安全与数据

- `/system` 可写意味着你有完整 root 权限：改坏 `/system/bin/init` 之类会开不了机（可重新刷 zip 恢复）。
- 不要把第三方 `.so` 直接拷进 `/system/lib64` 覆盖系统库（会把系统搞坏）；放 `/data` 或 `/data/linux`。
- 加密：userdata 默认启用 fileencryption（FBE），TWRP 可能无法解密；刷机前用 sideload/format data 即可。
- 回滚：用小米官方 fastboot 线刷包（MIUI）`fastboot flash` 各分区恢复出厂；备份的 persist/modem 用 `fastboot flash` 恢复。

## 常见问题

| 现象 | 处理 |
|---|---|
| `/system` 挂载是 `ro` | 确认刷的是本 ROM 的 boot/system，DTB fstab 已改为 rw；`mount -o remount,rw /system` 测试；看 `/proc/mounts` |
| LkTerminal 打开黑屏/闪退 | `adb logcat | grep -iE 'LkTerminal|jni_terminal|vterm'`，确认 `jni_libs` 与 `libjni_terminal` 在 `/system/lib64` |
| ROOT 按钮没反应 | 先装 Magisk APK，确认 Magisk 守护进程运行；或 `adb shell su` 看是否有授权弹窗 |
| `lklinux` 报错提取失败 | `su -c 'mkdir -p /data/linux && /system/bin/lkbusybox tar -xzf /system/linux/lklinux.tar.gz -C /data/linux'` 手工执行看报错 |
| 进不去系统 | 重新 `adb sideload` zip（数据不保）或刷回 MIUI 官方包 |
