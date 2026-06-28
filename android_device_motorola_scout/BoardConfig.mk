#
# Copyright (C) 2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

DEVICE_PATH := device/motorola/scout

# Architecture
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_ABI2 := 
TARGET_CPU_VARIANT := generic

TARGET_2ND_ARCH := arm
TARGET_2ND_ARCH_VARIANT := armv7-a-neon
TARGET_2ND_CPU_ABI := armeabi-v7a
TARGET_2ND_CPU_ABI2 := armeabi
TARGET_2ND_CPU_VARIANT := generic

# Assertions
TARGET_BOARD_INFO_FILE := $(DEVICE_PATH)/board-info.txt

# Platform
TARGET_BOARD_PLATFORM := mt6878
TARGET_BOOTLOADER_BOARD_NAME := scout

# Kernel / GKI
BOARD_USES_GENERIC_KERNEL_IMAGE := true
BOARD_KERNEL_PAGESIZE := 4096
BOARD_BOOT_HEADER_VERSION := 4
BOARD_MKBOOTIMG_ARGS := --header-version 4

# Vendor DLKM — deferred to full-ROM phase (triggers vendor image Soong graph)
# BOARD_USES_VENDOR_DLKMIMAGE := true
BOARD_USES_METADATA_PARTITION := true
BOARD_VENDOR_KERNEL_MODULES := $(wildcard $(DEVICE_PATH)/prebuilts/modules/*.ko)
BOARD_VENDOR_KERNEL_MODULES_LOAD := $(strip $(shell cat $(DEVICE_PATH)/prebuilts/modules.load 2>/dev/null))

# Device DTB and DTBO compilation/prebuilt paths
BOARD_INCLUDE_DTB_IN_BOOTIMG := true
BOARD_PREBUILT_DTBOIMAGE := $(DEVICE_PATH)/prebuilts/dtbo.img

# Bootloader / Fastboot
TARGET_NO_BOOTLOADER := true

# AVB — disabled for initial bring-up (re-enable + chain once booting)
BOARD_AVB_ENABLE := false
BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --set_hashtree_disabled true

# Partitions & Dynamic Partitions
BOARD_FLASH_BLOCK_SIZE := 131072
BOARD_SUPER_PARTITION_SIZE := 9126805504
BOARD_SUPER_PARTITION_GROUPS := motorola_dynamic_partitions
BOARD_MOTOROLA_DYNAMIC_PARTITIONS_SIZE := 9122611200
BOARD_MOTOROLA_DYNAMIC_PARTITIONS_PARTITION_LIST := system system_ext product

# Explicit copy-out names (vendor/odm/vendor_dlkm deferred to full-ROM phase)
TARGET_COPY_OUT_SYSTEM_EXT := system_ext
TARGET_COPY_OUT_PRODUCT := product

# Filesystem types (recovery-first: system partitions only)
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_SYSTEM_EXTIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE := erofs
# BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := erofs
# BOARD_ODMIMAGE_FILE_SYSTEM_TYPE := erofs
# BOARD_VENDOR_DLKMIMAGE_FILE_SYSTEM_TYPE := erofs

# A/B System Updates (Virtual A/B)
AB_OTA_UPDATER := true
AB_OTA_PARTITIONS := \
    boot \
    dtbo \
    system \
    system_ext \
    product \
    vbmeta

# Recovery (GKI: recovery resources move to vendor_boot)
BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT := true
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/rootdir/etc/fstab.mt6878

# Security & SEPolicy (device stub only for recovery-first)
# BOARD_VENDOR_SEPOLICY_DIRS += device/mediatek/sepolicy_vndr/lineage-23.2
BOARD_VENDOR_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy

# WiFi & Connectivity (deferred to full-ROM phase; FusionDroid tree ships libwifi-hal-wrapper, not libwifi-hal-mediatek)
# BOARD_WLAN_DEVICE := MediaTek
# WPA_SUPPLICANT_VERSION := VER_0_8_X
# BOARD_WPA_SUPPLICANT_DRIVER := NL80211
# BOARD_HOSTAPD_DRIVER := NL80211
# WIFI_DRIVER_FW_PATH_PARAM := "/sys/module/wlan/parameters/fwpath"
