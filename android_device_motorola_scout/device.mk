#
# Copyright (C) 2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Inherit from proprietary vendor makefile when available (deferred for recovery-first)
# $(call inherit-product-if-exists, vendor/motorola/scout/scout-vendor.mk)

# Overlays (RRO overlays for device-specific resources)
DEVICE_PACKAGE_OVERLAYS += \
    device/motorola/scout/overlay

# Rootdir copy files (fstab, init scripts — ramdisk only for recovery-first)
PRODUCT_COPY_FILES += \
    device/motorola/scout/rootdir/etc/fstab.mt6878:$(TARGET_COPY_OUT_RAMDISK)/fstab.mt6878

# Device-specific properties
PRODUCT_PROPERTY_OVERRIDES += \
    ro.sf.lcd_density=400 \
    ro.telephony.default_network=26

# Soong namespaces — device only for recovery-first (re-add hardware/* for full ROM)
PRODUCT_SOONG_NAMESPACES += \
    device/motorola/scout

# NOTE: Full HAL package list (audio.primary.mt6878, gralloc.mt6878, hwcomposer.mt6878,
# sensors.mt6878, NFC, vibrator, thermal, power) is intentionally omitted for the
# recovery-first build. These will be re-added and corrected against actual
# hardware/mediatek module names during the full-ROM phase.
