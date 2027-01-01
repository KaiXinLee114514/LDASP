#
# LKAndroid for Xiaomi Mi 6 (sagit)
# LineageOS 20 (Android 13) base + LKAndroid additions:
#   - LkTerminal app (libvterm-backed terminal with root toggle)
#   - preinstalled static busybox, Debian arm64 chroot archive and launcher
#   - Magisk APK for on-device root
#

# Inherit the standard LineageOS sagit product.
$(call inherit-product, device/xiaomi/sagit/lineage_sagit.mk)

# Re-brand as its own product while keeping the same device/out dir.
PRODUCT_NAME := lk_sagit
PRODUCT_DEVICE := sagit
PRODUCT_BRAND := Xiaomi
PRODUCT_MODEL := MI 6
PRODUCT_MANUFACTURER := Xiaomi

# Terminal app + Magisk APK (BUILD_PREBUILT from Android.mk)
PRODUCT_PACKAGES += \
    LkTerminal \
    Magisk-v31.1

# Linux-on-Android extras under /system
PRODUCT_COPY_FILES += \
    vendor/lkandroid/linux/lklinux.tar.gz:$(TARGET_COPY_OUT_SYSTEM)/linux/lklinux.tar.gz \
    vendor/lkandroid/bin/lkbusybox:$(TARGET_COPY_OUT_SYSTEM)/bin/lkbusybox \
    vendor/lkandroid/bin/lklinux:$(TARGET_COPY_OUT_SYSTEM)/bin/lklinux \
    vendor/lkandroid/etc/lkandroid/README.txt:$(TARGET_COPY_OUT_SYSTEM)/etc/lkandroid/README.txt
