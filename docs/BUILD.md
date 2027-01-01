# 构建 LKAndroid

目标：在 Debian 13 (trixie) x86_64 主机上从 LineageOS 20 源码编出 `lk_sagit-userdebug`。

## 环境要求

- 磁盘：源码 ~45GB（sync 后 `los20` 约 40GB）+ 输出 `out/` ~60–80GB → 预留 **120GB**
- 内存：16GB 起（32GB 更稳），或加 swap
- CPU：8 线程以上（`m -j$(nproc)`；16 线程机器可用 `-j8` 控制内存）
- 网络：能访问 GitHub（设备树/内核/vendor）与 USTC AOSP 镜像；国内建议挂代理，
  并对镜像域名设 `no_proxy`（否则 repo 走代理会 429）：

```bash
export https_proxy=http://127.0.0.1:7890 http_proxy=http://127.0.0.1:7890
export no_proxy="mirrors.ustc.edu.cn"
```

## 1. 装依赖（Debian 13）

```bash
sudo apt-get install -y --no-install-recommends \
  git git-lfs curl python3 make gcc g++ ccache bison flex zip unzip \
  libncurses-dev libssl-dev libxml2-utils lzop rsync squashfs-tools \
  zlib1g-dev libelf-dev liblz4-tool pngcrush schedtool xsltproc \
  g++-multilib gcc-multilib lib32z1-dev lib32readline-dev libxml2 \
  imagemagick default-jdk
```

> Debian 13 的 `default-jdk` 是 OpenJDK 21；AOSP 13 官方要求 JDK 11/17，但 21 经测试可编
> LineageOS 20（`EXPERIMENTAL_JAVA=21` 或 `JAVA_HOME` 指向 21），如遇 Soong 问题改用 JDK 17。
> `libncurses5` 在 trixie 已移除，不装也没关系（只影响内核 `make menuconfig`，编 ROM 不需要）。

## 2. 拉源码

```bash
./scripts/setup_repo.sh ~/lkandroid/los20
```

脚本做四件事：
1. `repo init -u https://github.com/LineageOS/android.git -b lineage-20.0 --git-lfs --depth=1`
2. 把 `manifest/lk_sagit.xml` 放进 `.repo/local_manifests/`（设备树、msm8998-common、内核、vendor、hardware/xiaomi）
3. `repo sync -c -j4 --no-clone-bundle --no-tags --force-sync`
4. 把 `vendor/lkandroid` 拷进源码树 `vendor/lkandroid`

> 国内网络：GitHub 上的设备树/内核如走代理不稳，可给 `git config` 换镜像或重试；
> AOSP 项目（`mirrors.ustc.edu.cn/aosp`）必须直连（`no_proxy`）。
> 同步是增量可重入的，失败后重跑即可。

## 3. 准备 Linux rootfs 与 Magisk

```bash
# 两次运行 build_linuxroot.sh（第一次 debootstrap，第二次装工具后打包）
sudo ./scripts/build_linuxroot.sh
sudo ./scripts/build_linuxroot.sh --pack     # 产出 vendor/lkandroid/linux/lklinux.tar.gz（~200MB）
./scripts/fetch_magisk.sh                    # 下载 Magisk v31.1 APK 到 vendor/lkandroid/etc/lkandroid/
```

需要 `debootstrap qemu-user-static binfmt-support`（脚本会检查）。
rootfs 是 Debian 13 trixie arm64，包含 bash/git/curl/wget/vim/less/file/unzip/zip/
python3/gcc/g++/make/libc6-dev/ca-certificates/netbase。

## 4. 应用 rw /system 补丁

```bash
./scripts/apply_patches.sh
```

补丁内容（详见 `patches/README.md`）：
- **内核 DTB fstab**：`kernel/xiaomi/msm8998` 的 `arch/arm/boot/dts/qcom/xiaomi/msm8998.dtsi`
  里 `android,fstab` 的 system/vendor `mnt_flags` `ro` → `rw`，`fsmgr_flags` `wait,verify` → `wait`（第一阶段的 `/system`、`/vendor` 由 DTB 挂载）
- **device tree**：`device/xiaomi/msm8998-common` 的 `BoardConfigCommon.mk` 确认 `BOARD_AVB_ENABLE=false`
  （LOS 20 已默认）；fstab.qcom 里 system/vendor 的 `ro,barrier=1 wait,recoveryonly` 去掉 `ro`（recovery 阶段用）
- 其它：确认没有 `BOARD_EXT4_SHARE_DUP_BLOCKS`（ext4 去重会阻碍 rw）

> 如果 `apply_patches.sh` 提示上下文不匹配（源码升级后行号变化），按 patch 文件手工改。

## 5. 编译

```bash
./scripts/build.sh
# 等价于：
#   cd los20
#   source build/envsetup.sh
#   lunch lk_sagit-userdebug
#   export LINEAGE_BUILD=sagit   # 产品名不是 lineage_*，手动设给 vendor/lineage 配置用
#   m -j8
```

> **注意**：`LINEAGE_BUILD` 必须为 `sagit`，否则 `vendor/lineage` 的 soong 配置不会加载
> （报错 `unknown variable '$(PATH_OVERRIDE_SOONG)'`）。`scripts/build.sh` 已自动导出。

首次编译 2–4 小时（16 线程）。产物在 `out/target/product/sagit/`：
`lineage-20.0-*-UNOFFICIAL-sagit.zip`、`boot.img`、`system.img`、`vendor.img`。

## 6. Magisk 处理 boot

```bash
./scripts/patch_boot_magisk.sh out/target/product/sagit/boot.img \
    out/target/product/sagit/magisk-boot.img
```

使用主机上的 x86_64 `magiskboot`（从 Magisk APK 提取）直接解包/重打包 boot，不需要连手机。

## 7. 发布

- 把 `lineage-20.0-*.zip` 改名为 `lkandroid-20.0-*-sagit.zip`，附 `magisk-boot.img`
- 上传 GitHub Releases（仓库 `KaiXinLee114514/LKAndroid`）

## 常见问题

- **repo sync 报 429**：USTC 限流，降 `-j4` 或重试；`no_proxy` 确认包含 `mirrors.ustc.edu.cn`。
- **GitHub 访问失败**：代理节点失效时切订阅（mihomo 控制器 `127.0.0.1:9090`）。
- **`m` 报 Java 版本错误**：`export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64` 或 `EXPERIMENTAL_JAVA=21`。
- **内存不足**：`m -j4` 或加 swapfile（`fallocate -l 16G /swapfile`）。
- **`clang.real: error while loading shared libraries: libncurses.so.5`**：Renderscript 用旧版预编译 clang（3.8）依赖 ncurses5；Debian 12/13 默认只有 ncurses6。安装 `libncurses5` + `libtinfo5`（如从 Debian bookworm 下载 deb 解包到 `/usr/local/lib` 后 `ldconfig`）。
- **`external/chromium-webview/prebuilt/*/webview.apk` missing**：git-lfs 对象没拉全；进对应目录 `git lfs pull`（或 `git lfs fetch` 后 `git reset --hard`），确认文件大小与 sha256 与 LFS 指针一致。
