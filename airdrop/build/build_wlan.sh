#!/bin/bash
# Out-of-tree build of the MTK gen4m Wi-Fi driver (wlan_drv_gen4m_6878.ko) for scout.
#
# Layout expected under $TOP (all at Motorola tag MMI-A171VCH.41-15):
#   $TOP/vendor/mediatek/kernel_modules/connectivity/{conninfra,connfem,common,wlan/adaptor,wlan/core/gen4m}
#   $TOP/kernel_device_modules-6.1
# $KSRC: the scout kernel tree, prepared once in $KOUT with the phone's /proc/config.gz
#        (TRIM_UNUSED_KSYMS off, keep DEBUG_INFO_BTF so struct module stays 0x440 bytes), then
#        make O=$KOUT ARCH=arm64 LLVM=1 olddefconfig modules_prepare
# Clang: prebuilts clang-r547379 on PATH.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
: "${TOP:?set TOP}" "${KSRC:?set KSRC}" "${KOUT:?set KOUT}"
set -a; . "$HERE/devcfg.vars"; TARGET_BUILD_VARIANT=user; CONFIG_SNIFFER_RADIOTAP=y; set +a
KDM=$TOP/kernel_device_modules-6.1
G=$TOP/vendor/mediatek/kernel_modules/connectivity/wlan/core/gen4m
make -C "$KSRC" O="$KOUT" -j"$(nproc)" ARCH=arm64 LLVM=1 LLVM_IAS=1 M="$G" TOP="$TOP" \
  MODULE_NAME=wlan_drv_gen4m_6878 SEGMENT=SP DEVICE_MODULES_PATH="$KDM" \
  KBUILD_EXTRA_SYMBOLS="${SYMVERS:-$HERE/all.symvers}" \
  EXTRA_CFLAGS="-ffile-prefix-map=$TOP=/scoutdrop/top -ffile-prefix-map=$KOUT=/scoutdrop/kout -ffile-prefix-map=$KSRC=/scoutdrop/kernel -I$KDM/include -I$KDM/include/uapi $(cat "$HERE/devcfg.cflags")" "$@" modules
# Before insmod: compare .gnu.linkonce.this_module size with the shipped module (0x440).
llvm-readelf -S "$G/wlan_drv_gen4m_6878.ko" | grep this_module
