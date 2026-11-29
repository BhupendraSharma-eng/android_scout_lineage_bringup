#!/usr/bin/env -S PYTHONPATH=../../../tools/extract-utils python3
#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#

from extract_utils.fixups_blob import (
    blob_fixup,
    blob_fixups_user_type,
)
from extract_utils.fixups_lib import (
    lib_fixups,
    lib_fixups_user_type,
)
from extract_utils.main import (
    ExtractUtils,
    ExtractUtilsModule,
)

namespace_imports = [
    'device/motorola/scout',
    'hardware/mediatek',
    'hardware/mediatek/libion_mtk',
    'hardware/motorola',
]


def lib_fixup_vendor_suffix(lib: str, partition: str, *args, **kwargs):
    return f'{lib}_{partition}' if partition == 'vendor' else None


# Libraries shipped in both vendor and system_ext: the vendor copy gets
# MODULE_SUFFIX=_vendor in proprietary-files.txt, so references must match.
lib_fixups: lib_fixups_user_type = {
    **lib_fixups,
    (
        'libneuron_graph_delegate.mtk',
        'libtflite_mtk',
        'vendor.mediatek.hardware.apuware.utils-V1-ndk',
        'vendor.mediatek.hardware.apuware.utils@2.0',
        'vendor.mediatek.hardware.videotelephony-V1-ndk',
    ): lib_fixup_vendor_suffix,
}

# Stock libraries whose names collide with AOSP modules are shipped renamed
# (see proprietary-files.txt); every user found via ELF NEEDED is patched here.
blob_fixups: blob_fixups_user_type = {
    # Use stock fingerprint vendor markers as read-only probe hints.
    'vendor/bin/init.oem.fingerprint2.sh': blob_fixup()
        .patch_file('patches/fingerprint-persist-read-only.patch'),
    'vendor/etc/audio_effects.xml': blob_fixup()
        .patch_file('patches/dolby-headtracking/audio_effects.xml.patch'),
    'vendor/etc/bluetooth_audio_policy_configuration.xml': blob_fixup()
        .patch_file('patches/dolby-headtracking/bluetooth_audio_policy_configuration.xml.patch'),
    'vendor/etc/sensors/hals.conf': blob_fixup()
        .patch_file('patches/dolby-headtracking/hals.conf.patch'),
    # camera.common V2 is an unfrozen development version in source; V1 is the frozen one (as lyriq)
    'vendor/lib64/mt6878/libmtkcam_hal_aidl_common.so': blob_fixup()
        .replace_needed('android.hardware.camera.common-V2-ndk.so', 'android.hardware.camera.common-V1-ndk.so'),
    'vendor/lib64/hw/android.hardware.audio@7.1-impl-mediatek.so': blob_fixup()
        .replace_needed('android.hardware.audio@7.1-util.so', 'android.hardware.audio@7.1-util-stock.so'),
    # stock Wi-Fi HAL, renamed: the AOSP source tree has a module named android.hardware.wifi-service-lazy
    'vendor/bin/hw/android.hardware.wifi-service-stock': blob_fixup()
        .replace_needed('libwifi-hal.so', 'libwifi-hal-stock.so'),
    'vendor/etc/init/android.hardware.wifi-service-stock.rc': blob_fixup()
        .regex_replace(r'/vendor/bin/hw/android\.hardware\.wifi-service-lazy', '/vendor/bin/hw/android.hardware.wifi-service-stock'),
    'vendor/lib64/hw/audio.primary.mediatek.so': blob_fixup()
        .replace_needed('libalsautils.so', 'libalsautils-stock.so')
        .replace_needed('vendor.mediatek.hardware.bluetooth.audio-V1-ndk.so', 'vendor.mediatek.hardware.bluetooth.audio-V2-ndk.so')
        .replace_needed('libtinyxml2.so', 'libtinyxml2-v34.so'),
    # android.hardware.bluetooth.audio-V3 (source) imports audio.common-V2, while MTK BT audio V1
    # imports audio.common-V1: move the MTK interface to V2, which also imports audio.common-V2
    (
        'vendor/lib64/android.hardware.bluetooth.audio-impl-mediatek.so',
        'vendor/lib64/libbluetooth_audio_session_aidl_mtk.so',
        'vendor/lib64/hw/vendor.mediatek.hardware.bluetooth.audio@2.1-impl.so',
        'vendor/lib64/hw/vendor.mediatek.hardware.bluetooth.audio@2.2-impl.so',
    ): blob_fixup()
        .replace_needed('vendor.mediatek.hardware.bluetooth.audio-V1-ndk.so', 'vendor.mediatek.hardware.bluetooth.audio-V2-ndk.so'),
    # Stock libkeymint (keymint V3) shipped as libkeymint-mtk; source libkeymint is V4
    'vendor/lib64/libtpa.so': blob_fixup()
        .replace_needed('libkeymint.so', 'libkeymint-mtk.so'),
    'vendor/lib64/libkeymint-mtk.so': blob_fixup()
        .replace_needed('lib_android_keymaster_keymint_utils.so', 'lib_android_keymaster_keymint_utils-mtk.so'),
    # Stock Awinic RichTap vibrator HAL (aw862xx) installed as -richtap; hardware/mediatek's HAL only drives leds/vibrator
    'vendor/etc/init/vibrator-mtk-default.rc': blob_fixup()
        .regex_replace(r'(/vendor/bin/hw/android\.hardware\.vibrator-service\.mediatek)(\s)', r'\1-richtap\2'),
    # Stock thermal HAL installed as -stock so it does not override hardware/mediatek's source module
    'vendor/etc/init/thermal-mediatek.rc': blob_fixup()
        .regex_replace(r'(/vendor/bin/hw/android\.hardware\.thermal-service\.mediatek)(\s)', r'\1-stock\2'),
    (
        'vendor/lib64/libcodec2_mtk_vdec.so',
        'vendor/lib64/libcodec2_mtk_venc.so',
    ): blob_fixup()
        .replace_needed('libformatter.so', 'libformatter-mtk.so'),
    'system_ext/lib64/libimsma.so': blob_fixup()
        .replace_needed('libsink.so', 'libsink-mtk.so'),
    'vendor/bin/mnld': blob_fixup()
        .replace_needed('libmnl.so', 'libmnl-mtk.so'),
    'vendor/lib64/hw/android.hardware.soundtrigger3-impl.so': blob_fixup()
        .replace_needed('libaudio_aidl_conversion_common_ndk.so', 'libaudio_aidl_conversion_common_ndk_prebuilt.so'),
    # AIDL version unification (Soong 'multiple versions of the same aidl_interface'); found with
    # tools/aidl_unify.py. graphics.common/sensors are types/client-side; allocator V1 users are clients.
    (
        'vendor/bin/hw/mt6878/android.hardware.graphics.allocator-V2-service-mediatek.mt6878',
        'vendor/lib64/egl/mt6878/libGLES_mali.so',
        'vendor/lib64/hw/mt6878/android.hardware.graphics.allocator-V2-mediatek.so',
        'vendor/lib64/hw/mt6878/android.hardware.graphics.mapper@4.0-impl-mediatek.so',
        'vendor/lib64/hw/mt6878/mapper.mediatek.so',
        'vendor/lib64/libaimemc.so',
        'vendor/lib64/libcodec2_fsr.so',
        'vendor/lib64/libcodec2_vpp_AIMEMC_plugin.so',
        'vendor/lib64/libcodec2_vpp_AISR_plugin.so',
        'vendor/lib64/vendor.mediatek.hardware.camera.isphal-V1-ndk.so',
        'vendor/lib64/vendor.mediatek.hardware.pq_aidl-V2-ndk.so',
        'vendor/lib64/vendor.mediatek.hardware.pq_aidl-V4-ndk.so',
        'vendor/lib64/vendor.mediatek.hardware.pq_aidl-V7-ndk.so',
    ): blob_fixup()
        .replace_needed('android.hardware.graphics.common-V4-ndk.so', 'android.hardware.graphics.common-V7-ndk.so'),
    (
        'vendor/lib64/libmtkcam_grallocutils_aidlv1helper.so',
        'vendor/lib64/mt6878/libmtkcam_grallocutils.so',
    ): blob_fixup()
        .replace_needed('android.hardware.graphics.allocator-V1-ndk.so', 'android.hardware.graphics.allocator-V2-ndk.so')
        .replace_needed('android.hardware.graphics.common-V4-ndk.so', 'android.hardware.graphics.common-V7-ndk.so'),
    (
        'vendor/lib64/mt6878/libpqconfig.so',
    ): blob_fixup()
        .replace_needed('android.hardware.sensors-V2-ndk.so', 'android.hardware.sensors-V3-ndk.so'),
    'vendor/lib64/hw/hwcomposer.mtk_common.so': blob_fixup()
        .add_needed('libui_shim.so'),
    (
        'vendor/bin/hw/motorola.hardware.sensorext-service',
        'vendor/lib64/hw/mt6878/vendor.mediatek.hardware.pq_aidl-impl.so',
    ): blob_fixup()
        .add_needed('libui_shim.so')
        .replace_needed('libtinyxml2.so', 'libtinyxml2-v34.so'),
    # Android 14 blobs are built against the A14 tinyxml2 ABI (XMLDocument layout changed:
    # libpowerhal's stack-allocated XMLDocument overflowed and the power HAL crash-looped)
    (
        'vendor/lib64/lib_power_applist.so',
        'vendor/lib64/libpowerhal.so',
        'vendor/lib64/libpqxmlflagparser.so',
        'vendor/lib64/libpqxmlparser.so',
        'vendor/lib64/librt_extamp_intf.so',
        'vendor/lib64/libsilkybrightnesscore.so',
        'vendor/lib64/mt6878/libmmlpqImpl.so',
    ): blob_fixup()
        .replace_needed('libtinyxml2.so', 'libtinyxml2-v34.so'),
}  # fmt: skip

module = ExtractUtilsModule(
    'scout',
    'motorola',
    blob_fixups=blob_fixups,
    lib_fixups=lib_fixups,
    namespace_imports=namespace_imports,
    add_firmware_proprietary_file=True,
)

if __name__ == '__main__':
    utils = ExtractUtils.device(module)
    utils.run()
