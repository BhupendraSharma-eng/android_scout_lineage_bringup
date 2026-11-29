#
# Copyright (C) The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

DEVICE_PATH := device/motorola/scout

# Enforce generic ramdisk allow list
$(call inherit-product, $(SRC_TARGET_DIR)/product/generic_ramdisk.mk)

# Project ID Quota
$(call inherit-product, $(SRC_TARGET_DIR)/product/emulated_storage.mk)

# Virtual A/B with vendor ramdisk (zstd compressed snapshots)
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/launch_with_vendor_ramdisk.mk)
PRODUCT_VIRTUAL_AB_COMPRESSION_METHOD := zstd

AB_OTA_POSTINSTALL_CONFIG += \
    RUN_POSTINSTALL_system=true \
    POSTINSTALL_PATH_system=system/bin/otapreopt_script \
    FILESYSTEM_TYPE_system=erofs \
    POSTINSTALL_OPTIONAL_system=true

AB_OTA_POSTINSTALL_CONFIG += \
    RUN_POSTINSTALL_vendor=true \
    POSTINSTALL_PATH_vendor=bin/checkpoint_gc \
    FILESYSTEM_TYPE_vendor=erofs \
    POSTINSTALL_OPTIONAL_vendor=true

PRODUCT_PACKAGES += \
    checkpoint_gc \
    otapreopt_script \
    update_engine \
    update_engine_sideload \
    update_verifier

# Display density (1220x2712 @ 450 dpi)
PRODUCT_AAPT_CONFIG := normal
PRODUCT_AAPT_PREF_CONFIG := xxhdpi

# Shipping API level (stock: ro.product.first_api_level=35, ro.board.first_api_level=34)
PRODUCT_SHIPPING_API_LEVEL := 35
BOARD_SHIPPING_API_LEVEL := 34

# Stock vendor is Android 14 (ro.vndk.version=34): ship the VNDK v34 APEX
PRODUCT_EXTRA_VNDK_VERSIONS := 34

# Partitions
PRODUCT_USE_DYNAMIC_PARTITIONS := true

# Audio
# HIDL audio service wrapper; the stock audio.primary.mediatek / @7.1-impl blobs do the work.
PRODUCT_PACKAGES += \
    android.hardware.audio.service.mediatek \
    android.hardware.audio.effect@7.0-impl \
    android.hardware.bluetooth.audio@2.1-impl \
    audio.r_submix.default \
    audio.usb.default

# Bluetooth
PRODUCT_PACKAGES += \
    android.hardware.bluetooth-service.mediatek

# Bootcontrol
PRODUCT_PACKAGES += \
    android.hardware.boot-service.mediatek \
    android.hardware.boot-service.mediatek_recovery

# Chipinfo / connectivity
PRODUCT_PACKAGES += \
    chipinfo \
    conninfra_loader

# DRM
PRODUCT_PACKAGES += \
    android.hardware.drm-service.clearkey

# Graphics
PRODUCT_PACKAGES += \
    android.hardware.memtrack-service.mediatek \
    android.hardware.renderscript@1.0-impl

# Health
PRODUCT_PACKAGES += \
    android.hardware.health-service.mediatek \
    android.hardware.health-service.mediatek-recovery

# Charging control (Settings > Battery > Charging control): Motorola adaptive-charge
# module limits. upper_limit must be written before lower_limit (the HAL does max first).
PRODUCT_PACKAGES += \
    vendor.lineage.health-service.default

$(call soong_config_set_bool,lineage_health,charging_control_supports_limit,true)
$(call soong_config_set_bool,lineage_health,charging_control_supports_toggle,false)
$(call soong_config_set_bool,lineage_health,charging_control_supports_bypass,false)
$(call soong_config_set,lineage_health,charging_control_limit_start_path,/sys/module/qpnp_adaptive_charge/parameters/lower_limit)
$(call soong_config_set,lineage_health,charging_control_limit_stop_path,/sys/module/qpnp_adaptive_charge/parameters/upper_limit)

# Init
PRODUCT_COPY_FILES += \
    $(DEVICE_PATH)/configs/compat_framework_overrides.xml:$(TARGET_COPY_OUT_PRODUCT)/etc/appcompat/compat_framework_overrides.xml

PRODUCT_PACKAGES += \
    fstab.mt6878 \
    init.aee.rc \
    zz.scout.nfc_gating.rc \
    zz.scout.mtkpower_applist.rc \
    zz.scout.usb_gadget.rc \
    init.cgroup.rc \
    init.connectivity.common.rc \
    init.connectivity.rc \
    init_conninfra.rc \
    init.mmi.backup.trustlet.rc \
    init.mmi.chipset.rc \
    init.mmi.overlay.rc \
    init.mmi.rc \
    init.mmi.tcmd.rc \
    init.mmi.usb.configfs.rc \
    init.modem.rc \
    init.mt6878.rc \
    init.mt6878.usb.rc \
    init.mtkgki.rc \
    init.project.rc \
    init.pstore.rc \
    init.recovery.mt6878.rc \
    init.sensor_2_0.rc \
    ueventd.mt6878.rc

PRODUCT_COPY_FILES += \
    $(DEVICE_PATH)/init/fstab.mt6878:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/first_stage_ramdisk/fstab.mt6878

# Keystore (Wi-Fi)
PRODUCT_PACKAGES += \
    android.system.wifi.keystore@1.0.vendor \
    libkeystore-engine-wifi-hidl:64 \
    libkeystore-wifi-hidl:64

# NFC / Secure element (NFC SKUs: bn, bne, dn, dne)
PRODUCT_PACKAGES += \
    android.hardware.nfc-service.nxp \
    android.hardware.secure_element-service.nxp \
    com.android.nfc_extras \
    Tag

# ODM SKU permissions (sku/permissions/sku_<sku>/ -> odm/etc/permissions/sku_<sku>/)
PRODUCT_COPY_FILES += \
    $(call find-copy-subdir-files,*,$(DEVICE_PATH)/sku/permissions,$(TARGET_COPY_OUT_ODM)/etc/permissions)

# Overlays (MediaTek system-side resources)
$(call inherit-product, hardware/mediatek/overlay/mssi.mk)

# Properties
include hardware/mediatek/configs/properties/vendor_logtag.mk

# Radio / IMS (MediaTek telephony frameworks)
$(call inherit-product, hardware/mediatek/frameworks/mediatek-frameworks.mk)
ENABLE_VENDOR_RIL_SERVICE := true

# Sensors (AOSP multihal; stock sensors.mt6878 / sensors.moto sub-HALs)
PRODUCT_PACKAGES += \
    android.hardware.sensors-service.multihal \
    sensors.dynamic_sensor_hal

# HIDL: AOSP only adds hwservicemanager for shipping API <= 34 (we ship 35), but the
# stock vendor has HIDL HALs and init.mt6878.rc waits for hwservicemanager.ready on late-fs
PRODUCT_PACKAGES += \
    android.hidl.allocator@1.0-service \
    android.hidl.memory@1.0-impl \
    hwservicemanager \
    vndservicemanager

# Feature permissions (AOSP prebuilt_etc modules; the stock copies are skipped by the blob list)
PRODUCT_PACKAGES += \
    android.hardware.bluetooth_le.prebuilt.xml \
    android.hardware.bluetooth.prebuilt.xml \
    android.hardware.camera.concurrent.prebuilt.xml \
    android.hardware.location.gps.prebuilt.xml \
    android.hardware.sensor.accelerometer.prebuilt.xml \
    android.hardware.sensor.barometer.prebuilt.xml \
    android.hardware.sensor.compass.prebuilt.xml \
    android.hardware.sensor.gyroscope.prebuilt.xml \
    android.hardware.sensor.hifi_sensors.prebuilt.xml \
    android.hardware.sensor.light.prebuilt.xml \
    android.hardware.sensor.proximity.prebuilt.xml \
    android.hardware.sensor.stepcounter.prebuilt.xml \
    android.hardware.sensor.stepdetector.prebuilt.xml \
    android.hardware.telephony.ims.prebuilt.xml \
    android.hardware.usb.accessory.prebuilt.xml \
    android.hardware.vulkan.compute-0.prebuilt.xml \
    android.hardware.vulkan.level-1.prebuilt.xml \
    android.hardware.vulkan.version-1_3.prebuilt.xml \
    android.hardware.wifi.direct.prebuilt.xml \
    android.hardware.wifi.passpoint.prebuilt.xml \
    android.hardware.wifi.prebuilt.xml \
    android.software.device_id_attestation.prebuilt.xml \
    android.software.ipsec_tunnels.prebuilt.xml \
    android.software.opengles.deqp.level-2023-03-01.prebuilt.xml \
    android.software.verified_boot.prebuilt.xml \
    android.software.vulkan.deqp.level-2023-03-01.prebuilt.xml

# Overlays (device framework defaults: navigation bar, 120 Hz peak refresh)
PRODUCT_PACKAGES += \
    ApertureResScout \
    FrameworksResScoutDefaults \
    SettingsResScout \
    SystemUIResScout

# Permissions (MTK telephony priv-apps in system_ext)
PRODUCT_PACKAGES += \
    moto-telephony.xml \
    privapp-permissions-scout-mtk.xml

# Shims
PRODUCT_PACKAGES += \
    libaed \
    libtinyxml2-v34 \
    libui_shim

# Soong namespaces
PRODUCT_SOONG_NAMESPACES += \
    $(DEVICE_PATH) \
    hardware/mediatek \
    hardware/mediatek/libion_mtk \
    hardware/mediatek/wlan/wifi_hal \
    hardware/motorola

# Thermal / Power
# Stock MediaTek thermal and mtkpower HALs are shipped as blobs (tuned configs
# under vendor/etc/thermal and vendor/etc/power_app_cfg.xml). Moving to the
# source HALs needs device-tested thermal_info_config.json / powerhint.json.

# USB
PRODUCT_PACKAGES += \
    android.hardware.usb-service.mediatek \
    android.hardware.usb.gadget-service.mediatek

# Vibrator: stock Awinic RichTap HAL (blob, installed as -richtap), see extract-files.py

# Wi-Fi: stock lazy AIDL V1 HAL + stock libwifi-hal (blobs, see extract-files.py). The
# AOSP V4 HAL could not enumerate wlan0 (configureChip error, no STA iface).
PRODUCT_PACKAGES += \
    android.hardware.wifi-V1-ndk.vendor \
    hostapd \
    wpa_supplicant \
    wpa_supplicant.conf \
    wlan_assistant

# Inherit the proprietary files
# Dolby Atmos DAX3
PRODUCT_COPY_FILES += \
    $(DEVICE_PATH)/dolby/permissions/com.motorola.frameworks.core.addon.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/permissions/com.motorola.frameworks.core.addon.xml \
    $(DEVICE_PATH)/dolby/permissions/moto-checkin.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/permissions/moto-checkin.xml \
    $(DEVICE_PATH)/dolby/permissions/moto-core_services.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/permissions/moto-core_services.xml \
    $(DEVICE_PATH)/dolby/permissions/moto-settings.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/permissions/moto-settings.xml \
    $(DEVICE_PATH)/dolby/permissions/motoaudioeffectsdk.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/permissions/motoaudioeffectsdk.xml \
    $(DEVICE_PATH)/dolby/permissions/privapp-permissions-com.dolby.daxservice.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/permissions/privapp-permissions-com.dolby.daxservice.xml \
    $(DEVICE_PATH)/dolby/permissions/com.motorola.dolby.dolbyui.dax3.features.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/permissions/com.motorola.dolby.dolbyui.dax3.features.xml \
    $(DEVICE_PATH)/dolby/sysconfig/hiddenapi-whitelist-com.motorola.dolby.dolbyui.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/sysconfig/hiddenapi-whitelist-com.motorola.dolby.dolbyui.xml

# Moto Camera 5 and its postprocessing engine
include $(DEVICE_PATH)/camera/device.mk

# Google apps (lean MindTheGapps selection). Build with SCOUT_GAPPS=true for the GApps variant.
# (Not WITH_GMS: LineageOS uses that to drop its own Dialer/Messaging for a full GMS comms suite.)
ifeq ($(SCOUT_GAPPS),true)
include $(DEVICE_PATH)/gapps.mk
endif

$(call inherit-product, vendor/motorola/scout/scout-vendor.mk)
