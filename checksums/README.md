# 校验和清单

本目录固定记录构建/刷机所需二进制输入的校验和（相对仓库根目录的路径）：

| 文件 | 说明 |
|---|---|
| `SHA256SUMS` | SHA-256 清单（**推荐**，用于校验完整性） |
| `MD5SUMS` | MD5 清单（仅兼容老工具/老教程；MD5 已不安全，不要用于信任判断） |

校验方式（在仓库根目录执行）：

```bash
sha256sum -c checksums/SHA256SUMS
md5sum -c checksums/MD5SUMS
```

清单内容：

- `vendor/lkandroid/bin/lkbusybox` — 静态 arm64 busybox 1.38.0-3+b3（来自 Debian 包，已随仓库提交）
- `vendor/lkandroid/etc/lkandroid/Magisk-v31.1.apk` — Magisk v31.1 官方 APK（`scripts/fetch_magisk.sh` 下载）
- `vendor/lkandroid/linux/lklinux.tar.gz` — Debian trixie arm64 chroot 压缩包（`scripts/build_linuxroot.sh` 生成；**这是当前构建的哈希**，重新生成 rootfs 后可能变化）

> 刷机包（`lineage-20.0-*.zip`、`magisk-boot.img`）的校验和由 `scripts/make_checksums.sh`
> 在构建/打包收尾时自动生成到 `release/` 目录（`SHA256SUMS` + `MD5SUMS`），并随 GitHub Releases 一同发布。
