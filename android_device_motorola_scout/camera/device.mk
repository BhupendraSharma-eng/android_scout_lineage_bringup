# SPDX-License-Identifier: Apache-2.0
# Include from device/motorola/scout/device.mk after DEVICE_PATH is defined.

# setup-makefiles.py normally emits these package selections as well.
PRODUCT_PACKAGES += \
    MotCamera5 \
    MotoSignatureApp \
    com.motorola.motosignature \
    libenginepostproc.moto \
    libmtkperf_client.mtk \
    vendor.mediatek.hardware.mtkpower-V2-ndk_camera_system_ext \
    vendor.mediatek.hardware.mtkpower@1.0_camera_system_ext \
    vendor.mediatek.hardware.mtkpower@1.1_camera_system_ext \
    vendor.mediatek.hardware.mtkpower@1.2_camera_system_ext

PRODUCT_COPY_FILES += \
    $(DEVICE_PATH)/camera/permissions/com.motorola.motosignature.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/permissions/com.motorola.motosignature.xml \
    $(DEVICE_PATH)/camera/permissions/motcamera5-engine-gids.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/permissions/motcamera5-engine-gids.xml \
    $(DEVICE_PATH)/camera/permissions/motcamera5-features.xml:$(TARGET_COPY_OUT_PRODUCT)/etc/permissions/motcamera5-features.xml \
    $(DEVICE_PATH)/camera/permissions/motcamera5-privapp.xml:$(TARGET_COPY_OUT_PRODUCT)/etc/permissions/motcamera5-privapp.xml \
    $(DEVICE_PATH)/camera/sysconfig/motcamera5-hiddenapi.xml:$(TARGET_COPY_OUT_PRODUCT)/etc/sysconfig/motcamera5-hiddenapi.xml \
    $(DEVICE_PATH)/camera/sysconfig/motcamera5-initial-state.xml:$(TARGET_COPY_OUT_PRODUCT)/etc/sysconfig/motcamera5-initial-state.xml \
    $(DEVICE_PATH)/camera/public.libraries-moto.txt:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/public.libraries-moto.txt \
    $(DEVICE_PATH)/camera/public.libraries-mtk.txt:$(TARGET_COPY_OUT_SYSTEM)/etc/public.libraries-mtk.txt

# Keep each key defined once. These are the full stock scout values.
PRODUCT_VENDOR_PROPERTIES += \
    persist.vendor.camera.expose.aux=1 \
    vendor.camera.aux.packagelist=com.motorola.camera3,com.motorola.camera5,com.motorola.motocit \
    vendor.camera.aux.packagelist2=com.motorola.ccc,com.android.settings,com.motorola.motointelligence
PRODUCT_SYSTEM_EXT_PROPERTIES += \
    ro.camera.cfa.packagelist=com.motorola.camera3,com.motorola.camera5,com.motorola.coresettingsext,com.motorola.actions

# Optional experiment after the Camera-only image passes validation.
# PRODUCT_PACKAGES += MotColorTone
