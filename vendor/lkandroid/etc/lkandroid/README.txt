LKAndroid (LineageOS 20 / Android 13 based)  for Xiaomi Mi 6 (sagit)
====================================================================

包含内容
--------
* LkTerminal   —— 基于 AOSP Terminal + libvterm 的终端 App，带工具栏：
                   ROOT / ESC / TAB / ^C / ^D / 方向键 / 软键盘
* /system/linux/lklinux.tar.gz  —— Debian 13 (trixie) arm64 chroot（约 650MB 解压后）
* /system/bin/lkbusybox         —— 静态 busybox（提取 rootfs / 挂载用）
* /system/bin/lklinux           —— chroot 启动脚本
* /system/etc/lkandroid/Magisk-v31.1.apk —— Magisk 管理器 APK

首次使用
--------
1) 刷入 ROM 后首次开机会进入设置向导；建议跳过联网（DeX/谷歌服务按需）。
2) 打开 LkTerminal。自带 Term 运行的是 /system/bin/sh（Android shell）。
3) 获取 root：
   - 先安装 Magisk App（默认没有自动装成应用）：
       在终端里（或用电脑 adb）：
         su        # Magisk 会弹授权；若没有 Manager 会失败
       *若还没有 Manager*：把 /system/etc/lkandroid/Magisk-v31.1.apk 安装为应用
       （adb install 或文件管理器从 /system 复制到 /sdcard 后点安装）。
       装好后重新打开 LkTerminal，按工具栏 ROOT（= 发送 su），在 Magisk 弹窗中允许。
4) 进入 Debian：
         su -c /system/bin/lklinux
   首次会解压 rootfs 到 /data/linux（约 1-2 分钟，650MB）。
   之后每次直接 `lklinux` 即可（在 root shell 里），进入 Debian bash，
   内含 bash / git / gcc / g++ / make / python3 / curl / wget / vim / less / zip 等。
   /sdcard、/system 已 bind 进 chroot。
5) 退出 Debian：exit，再 exit 退出 su。

注意
----
* /system 已改为可写（ext4 无 shared_blocks、无 AVB/verity），root 下可直接：
        mount -o remount,rw /   # 或 /system
  修改前请备份 /system 里要动的东西！
* 第三方库不要随手塞 /system/lib*，需要的话放 /data/linux 或 /data 下。
* Mi 6 的 boot 分区需刷入已用 Magisk 打过补丁的 boot.img（见构建产物）。
* 本项目 = LineageOS 20 源码 + vendor/lkandroid 增补，非官方构建；刷机有风险，先备份。
