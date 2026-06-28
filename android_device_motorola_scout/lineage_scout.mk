#
# Copyright (C) 2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Inherit from common LineageOS configurations
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/aosp_base_telephony.mk)
$(call inherit-product, vendor/lineage/config/common_full_phone.mk)

# Inherit from device configuration
$(call inherit-product, device/motorola/scout/device.mk)

# Device identifier metadata
PRODUCT_NAME := lineage_scout
PRODUCT_DEVICE := scout
PRODUCT_BRAND := Motorola
PRODUCT_MODEL := Motorola Edge 60 Fusion
PRODUCT_MANUFACTURER := motorola

# Target build fingerprints (can be refined with stock dump values for safety checks)
PRODUCT_GMS_CLIENTID_BASE := android-motorola

PRODUCT_BUILD_PROP_OVERRIDES += \
    PRODUCT_NAME=scout \
    PRIVATE_BUILD_DESC="scout_g-user 16 W1VCS36H.14-20-19-4 release-keys"

# Set build fingerprint
BUILD_FINGERPRINT := motorola/scout_g/scout:16/W1VCS36H.14-20-19-4/release-keys:user/release-keys
