LOCAL_PATH := $(call my-dir)

# Magisk APK is shipped in /system/etc/lkandroid/ (installed by the user with
# `adb install` or a file manager); it is not a system app so that it can be
# updated/reinstalled independently of the image.
include $(CLEAR_VARS)
LOCAL_MODULE := Magisk-v31.1
LOCAL_MODULE_SUFFIX := .apk
LOCAL_MODULE_CLASS := ETC
LOCAL_MODULE_TAGS := optional
LOCAL_MODULE_PATH := $(TARGET_OUT_ETC)/lkandroid
LOCAL_SRC_FILES := etc/lkandroid/Magisk-v31.1.apk
include $(BUILD_PREBUILT)
