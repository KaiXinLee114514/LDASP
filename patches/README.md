# patches/

这里存放 `scripts/apply_patches.sh` 需要应用到 AOSP 源码树的补丁。
补丁以 **LineageOS 20 `lineage-20.0`** 分支为基准，用 `git apply` 从源码根目录（`los20/`）应用。

## 补丁列表

| 文件 | 目标 | 作用 |
|---|---|---|
| `rw-system-kernel-dts.patch` | `kernel/xiaomi/msm8998/arch/arm/boot/dts/qcom/xiaomi/msm8998.dtsi` | 把第一阶段 DTB fstab 中 `system`（以及 `vendor`）的 `mnt_flags` 由 `ro,barrier=1,discard` 改为 `rw,barrier=1,discard`，同时把 `fsmgr_flags` 由 `wait,verify` 改为 `wait`（关闭 legacy verity），使 `/system` 在第一阶段以 rw 挂载并持久生效 |
| `rw-system-device.patch` | `device/xiaomi/msm8998-common/BoardConfigCommon.mk`、`rootdir/etc/fstab.qcom` | 确认 `BOARD_AVB_ENABLE=false`；fstab 里 system/vendor 的 `ro,barrier=1 wait,recoveryonly` 去掉 `ro`（recovery 阶段用） |
| `kernel-debian-support.patch` | `kernel/xiaomi/msm8998`（`sagit_defconfig`、`drivers/video/console/dummycon.c`、`drivers/usb/gadget/function/rndis.c`） | 为 Debian 底层开启 Debian 内核配置（`DEVTMPFS`、`FHANDLE`、`SYSVIPC`、`CGROUP_DEVICE/PIDS`、`VT`/`FRAMEBUFFER_CONSOLE`、`BINFMT_MISC`、USB configfs ACM+RNDIS 等，并关 `ANDROID_PARANOID_NETWORK`）；修掉原厂 Android 内核开 VT 后 dummycon.c 的笔误（`intf`/`DUMMY`）；rndis.o 被多个 gadget 模块共用时给 module_param 加 `KBUILD_MODNAME` 保护；关闭不用的 USB_F_GSI 避免 rndis.o 重复符号 |

## 为什么需要内核补丁

Android 10+ 的 `fs_mgr` 在**第二阶段**（`init.target.rc` 的 `mount_all /vendor/etc/fstab.qcom`）遇到
`/system` 时会跳过（内核已经把它挂好了）；`/vendor` 也一样。第一阶段真正的挂载来源是
**kernel DTB 里的 `android,fstab` 节点**：

```
fstab {
    compatible = "android,fstab";
    system {
        compatible = "android,system";
        dev = "/dev/block/platform/soc/1da4000.ufshc/by-name/system";
        type = "ext4";
        mnt_flags = "ro,barrier=1,discard";
        fsmgr_flags = "wait,verify";
    };
    vendor { ... };
};
```

所以只改 `/vendor/etc/fstab.qcom` 不够：必须把 DTB 里 `mnt_flags` 的 `ro` 改成 `rw`，并把 `fsmgr_flags` 的 `verify` 去掉（否则第一阶段会尝试 dm-verity，而本构建 `BOARD_AVB_ENABLE := false`、分区无 verity 元数据）。
（`apply_patches.sh` 会同时做两处；如果内核 DTS 行号随版本变化，脚本按内容替换并校验。）

## 校验

`apply_patches.sh` 应用后会打印检查结果：

```bash
grep -n 'mnt_flags\|fsmgr_flags' kernel/xiaomi/msm8998/arch/arm/boot/dts/qcom/xiaomi/msm8998.dtsi
```

期望 system/vendor 的 `mnt_flags` 不再包含 `ro`。

## 可选：跳过 AVB/verity

LineageOS 20 的 `msm8998-common` 默认 `BOARD_AVB_ENABLE := false`（非 A/B 的 sagit），
所以无需额外改 `avb` 参数；`fstab.qcom` 中 userdata 的 `fileencryption=ice` 保留（FBE 加密正常）。

## Debian 底层说明（kernel-debian-support.patch）

`kernel-debian-support.patch` 是 Mi 6 跑 Debian 必需的配置与编译修复：

- `sagit_defconfig` 追加：`DEVTMPFS(_MOUNT)`、`FHANDLE`、`SYSVIPC`、`POSIX_MQUEUE`、`AUTOFS4_FS`、`CGROUP_DEVICE`、`CGROUP_PIDS`、`DEVPTS_MULTIPLE_INSTANCES`、`PID_NS`/`IPC_NS`/`USER_NS`、`VT`/`VT_CONSOLE`/`HW_CONSOLE`/`VT_HW_CONSOLE_BINDING`/`DUMMY_CONSOLE`/`FRAMEBUFFER_CONSOLE`/`FRAMEBUFFER_CONSOLE_DETECT_PRIMARY`/`FONT_8x16`、`BINFMT_MISC`、`EXT4_FS_POSIX_ACL`、`SECURITY_SELINUX_BOOTPARAM`、`USB_CONFIGFS_ACM`、`USB_CONFIGFS_RNDIS`；并关 `ANDROID_PARANOID_NETWORK`（Debian 普通用户联网必需）、`USB_CONFIGFS_F_GSI`/`USB_F_GSI`（避免 `rndis.o` 进多个模块导致重复符号）。
- `dummycon.c`：原厂文件在 `CONFIG_VT` 打开后会因 `intf` 笔误与 `DUMMY` 占位符编译失败，改成实际函数名 `con_bmove`/`con_set_palette`/`con_scrolldelta`。
- `rndis.c`：`rndis.o` 被 `usb_f_rndis` / `usb_f_gsi` / `usb_f_qcrndis` 共用（multi-used）时不定义 `KBUILD_MODNAME`，把两处 `module_param`/`MODULE_PARM_DESC` 包进 `#ifdef KBUILD_MODNAME`。
