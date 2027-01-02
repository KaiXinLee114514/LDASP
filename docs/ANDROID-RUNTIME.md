# APK / Android 运行时在 LDASP 2.0 的路线（M2 预研）

> 目标：在 **Debian（systemd + XFCE）桌面**里点开 **APK** 能真正跑起来，和 DEB 应用共存。
> 当前状态：M1 只做了入口（Launcher 列出 APK、策略检查、`ldasp-apk-run` 占位），M2 再接运行时。
> 优先级按用户要求：**先能跑，不纠结安全模型**。

## 一句话结论

- **"Vulkan 转译 ART 或者反过来"在技术栈上不成立**：ART 是 Java/Kotlin → DEX → 机器码的运行时
  （`libart` + `libdexfile` + JIT/AOT），Vulkan 是 GPU 图形/计算 API；两者不在同一层，没有"Vulkan 和 ART
  互相转译"这种东西。中间隔的是 bionic libc、binder/ashmem、SurfaceFlinger/HWUI、gralloc 和 Adreno 用户态驱动。
- 真正要让 APK 跑起来，现实路线不是把 ART 搬到 glibc 上重新编译（依赖炸弹），而是**把 Android 用户态
  放进容器（LXC/Waydroid/Anbox 式）**，和 Debian 共用同一个 4.4 内核：内核里的 binder/ashmem/FUSE/
  overlayfs/namespaces/cgroups/seccomp 已经现成，缺的是 **binderfs、memfd、KMS/DRM** 这几项。
- 图形路径：本机没有 `CONFIG_DRM`，Android 的 SurfaceFlinger/HWC/gralloc 不能直接走 KMS；需要
  **软件渲染/headless SurfaceFlinger + 虚拟显示**，再把帧缓冲转发到 Debian 的 X11 窗口或 VNC。
  这是"能跑"的关键工程量所在，也是需要真机/内核侧配合验证的部分。

## 4.4 内核现状（`sagit_defconfig` 实际配置）

| 能力 | 状态 | 对 Android 用户态的意义 |
|---|---|---|
| `CONFIG_ANDROID_BINDER_IPC` | ✅ `y`，`ANDROID_BINDER_DEVICES="binder,hwbinder,vndbinder"` | legacy binder 驱动存在，会注册 `/dev/binder`、`/dev/hwbinder`、`/dev/vndbinder`；AOSP libbinder 默认 `/dev/binder`（`ProcessState.cpp:54`）可用 |
| `CONFIG_ANDROID_BINDERFS` | ❌ 4.4 内核中不存在 | 新版容器方案（Waydroid 等）常依赖 binderfs 做每容器独立 binder 实例；4.4 只能共享全局 `/dev/binder`，容器方案需绕过 binderfs 检查或打补丁 |
| `CONFIG_ASHMEM` | ✅ `y` | Android 13 的 `libcutils` 仍支持 ashmem（`/dev/ashmem`）；部分新代码走 memfd |
| `CONFIG_MEMFD_CREATE` | ❌ 未找到 | 4.4 没有 `memfd_create` 系统调用；Android 13 的 `libbinder`/`libcutils` 在部分路径会尝试 memfd，需要补丁回退 ashmem 或内核 backport（4.4 可 backport `memfd_create`，约 100 行） |
| `CONFIG_FUSE_FS` | ✅ `y` | 文件访问、sdcardfs/媒体扫描等可用（Android 13 用 FUSE 跑 `/sdcard`） |
| `CONFIG_OVERLAY_FS` | ✅ `y` | 容器镜像分层/只读系统层可用 |
| `CONFIG_NAMESPACES` + UTS/IPC/USER/PID/NET_NS | ✅ | LXC 容器必需 |
| `CONFIG_CGROUPS`（FREEZER/PIDS/DEVICE/CPUACCT/SCHED） | ✅ | 容器/进程管理可用；注意没有 `CGROUP_BPF`、无 `cgroup v2` 完整控制器（Android 13 用户态对 cgroup v2 支持可配置） |
| `CONFIG_SECCOMP_FILTER` | ✅ `y` | 容器 / ART 可能用到 |
| `CONFIG_UHID` | ✅ `y` | 部分输入/外设模拟 |
| `CONFIG_QCOM_KGSL` + `CONFIG_FB_MSM` | ✅ | Adreno GPU 内核驱动 + fbdev 存在；但 **Android 用户态的 Adreno GLES/Vulkan 库是 Android 构建产物**，且没有 DRM/KMS 显示输出链路 |
| `CONFIG_DRM` | ❌ `# CONFIG_DRM is not set` | 无 KMS；Wayland/wlroots、直接 DRM 页翻转、GBM 都不可用；Debian 桌面本身也走 X11 + fbdev 软件渲染 |
| `CONFIG_SECURITY_SELINUX` | ✅ `y`（启动 `selinux=0`） | Debian 不加载 sepolicy；Android 容器里若需要 SELinux 可设置 permissive（`androidboot.selinux=permissive` 或容器内 `setenforce 0`） |
| `CONFIG_VIRTUALIZATION` / KVM | ❌ | 不能跑 QEMU 加速的 Android 模拟器；不需要 |
| `CONFIG_ANDROID_PARANOID_NETWORK` | 关闭 | Debian 普通用户可连网；Android 容器里应无碍 |

## 为什么不能直接把 ART 放 Debian 上

- ART（`libart.so`、`libart-compiler.so`、`dex2oat`、`app_process`）是 Android 用户态二进制：
  - 链接 **bionic**（`libc.so`、`libm.so`、`libdl.so`、`liblog.so`、`libutils.so`、`libcutils.so`、
    `libbinder.so`、`libhidlbase.so`、`libbase.so`、`libz.so`…），不是 glibc；ABI、TLS、`/system` 路径、
    `linker64` 命名空间都与 Debian glibc 用户态不兼容。
  - 依赖 Android 的 init/属性系统（`/dev/__properties__`、`libpropertyinfoparser`）、APEX、`/system/bin` 工具链。
- 所以"在 Debian 桌面上直接 `apt install` 一个 ART 然后跑 APK"是走不通的；要么跑 AOSP 的 bionic 用户态
  （容器/chroot），要么自己重写一个 DEX 解释器（不现实，且兼容性/性能没意义）。

### 关于"Vulkan 转译 ART 或者反过来"

- 若意思是"**ART 跑在 Vulkan 上 / 用 Vulkan 加速 ART**"：ART 的 JIT/AOT 是 CPU 侧代码生成，不经过 Vulkan；
  Android 的 GPU 加速在图形栈（HWUI/RenderThread → Skia → Vulkan/GLES → Adreno），与 ART 无关。
- 若意思是"**Android 图形（Vulkan/GLES）在 Debian/X11 上跑**"：需要的是 Android 图形栈的转接，
  例如容器 + 虚拟显示（SurfaceFlinger 的软件/headless 后端）或 Android 侧 VNC/minicap 转发；
  自定义 Vulkan 翻译层属于"重造 GPU 驱动栈"，不建议作为 M2 起点。
- 若意思是"**把 Android 的 Vulkan 驱动给 Debian 用**"：Adreno 厂商 Vulkan/GLES 库是 Android 链接的
  bionic 产物，Debian glibc 不能直接 dlopen；Linux 侧有 Mesa/freedreno 但本内核无 DRM/KMS，
  无法走正常的 KMS/GBM 显示路径。此方向投入产出比低，暂不做主线。

## M2 分阶段路线（按"能跑"优先级）

### M2-0：内核/设备能力 spike（先验证再选型）

1. Debian 启动后确认 `/dev/binder`、`/dev/hwbinder`、`/dev/vndbinder`、`/dev/ashmem` 是否存在：
   - 若 4.4 的 `CONFIG_ANDROID_BINDER_DEVICES` 只注册了 misc device 但没建节点，需 `mknod` 或在 init 里补
     （AOSP binder 驱动在 `binder_init()` 中 `device_create`，Debian 的 devtmpfs 应自动出现；实机验证）。
2. 验证 `unshare -Urpf`、`mount --bind`、cgroup 控制器可用；跑一个极简 LXC 容器（busybox）确认 namespace 正常。
3. 确认 `memfd_create` 缺失对 Android 13 用户态的影响：如果 `libbinder`/`libcutils` 在启动时直接调
   `memfd_create`，优先**内核 backport memfd**（4.4 → 4.9 的 `mm/memfd.c` 很小，风险可控），或在 Android
   rootfs 里打补丁回退 ashmem。两条路都记录到实机验证清单。

### M2-1：Android 用户态容器（建议主线，目标"能跑 APK"）

- 复用已有 Android 13 产物：LDASP Android v1 的 `system.img` + `vendor.img` 本身就是 sagit 可用的
  Android 13 用户态（含 Adreno 库、HAL、framework），可直接作为容器根文件系统来源；或在 Debian 侧用
  LineageOS 20 的 system/vendor 解包。
- 容器形态：LXC（Debian 已装 `lxc-start` 主机工具）或 Waydroid 的容器层；4.4 没有 binderfs，需要：
  - 绕过/关闭 Waydroid 的 binderfs 检查，共享宿主 `/dev/binder`；
  - 图形：先 `SurfaceFlinger` headless/软件后端启动（`ro.hardware.egl=swiftshader`、`ro.hardware.gralloc=default`
    等属性组合），确认 `app_process`/`dex2oat`/`pm`/`am` 能跑；
  - 输入/显示转发：先文本验证（`am start` + `logcat` 看到 Activity 启动），再帧缓冲转发（VNC/截图/窗口）。
- `ldasp-apk-run`：目标最终替换为调用容器内的 `pm install` + `am start`（或 Waydroid 的 `waydroid app launch`），
  并在 `/run/ldasp-android/ready` 写入 ready 标记；Launcher 侧已经按这个约定写好，不用再改 UI。
- 风险：Waydroid/Anbox 主线面向 5.x+ 内核，4.4 上需要较多移植/降级；若 1–2 天内无法让 `app_process`
  在容器里起来，则降级到 M2-2。

### M2-2：降级方案（保底"能跑"）

- 若完整 Android 容器在 4.4 上阻塞：
  - 先保留**双启动共存**（现状）：Android 模式下 APK 原生跑，Debian 模式下 DEB 原生跑；Debian 桌面的
    Launcher 可列出 APK，但点击提示"请重启到 LDASP Android 运行"（或从 Debian 用 `kexec`/重启切换）。
  - 或做**无 GUI 的 Android 服务容器**（只跑 `am`/`pm`/`app_process` 命令行 + 后台服务），把重图形 APK 放到
    Android 启动模式。
- 这些都不需要改内核，能保证用户"APK 和 DEB 共存"至少有可用形态。

## 验收标准（M2）

- 最低（必须）：Debian 桌面 Launcher 里点一个测试 APK → 对应 Android 进程真的起来（`logcat`/`ps` 可见）、
  无 GUI 也算通过 `am start` + `dumpsys activity` 验证。
- 目标（尽量）：Launcher 点击后屏幕出现 APK 界面（容器虚拟显示转发到 Debian 桌面窗口），可触摸操作。
- 明确不做/不承诺：所有游戏/反作弊 APK、Google Play 服务依赖、Vulkan 游戏性能；这些在 4.4 + 无 DRM 的
  条件下需要单独评估。

## 待和用户确认

1. "Vulkan 转译 ART 或者反过来"具体指什么场景？（Android 游戏/图形在 Debian 上跑？还是 APK 安装/启动本身？）
2. M2 的"能跑"验收以哪个 APK 为准（给一个具体 APK 名字/类型最好；比如微信/QQ 这类重 APK 与无 GUI 工具类
   难度差很多）。
3. 是否接受"双启动切换"作为保底方案（若容器方案在 4.4 上不可行）。
