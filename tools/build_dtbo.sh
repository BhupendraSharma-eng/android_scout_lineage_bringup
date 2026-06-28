#!/bin/bash
# build_dtbo.sh — Build scout Indian (APEMEA) DTBO overlay image
set -e

KERNEL_ROOT="${HOME}/scout_kernel"
cd "${KERNEL_ROOT}"

TARGET_DIR="${HOME}/android/lineage/device/motorola/scout/prebuilts"
KERNEL_DIR="kernel_device_modules-6.1"
LINUX_KERNEL="kernel-6.1"
DTS_DIR="${KERNEL_DIR}/arch/arm64/boot/dts/mediatek"
# Indian subsidy / APEMEA retail variant
OVERLAY_DTS="${DTS_DIR}/mt6878-scout-apemea-dvt2-overlay.dts"

CLANG="${KERNEL_ROOT}/prebuilts/clang/host/linux-x86/clang-r487747c/bin/clang"
DTC="${KERNEL_ROOT}/out/target/product/scout/obj/KLEAF_OBJ/bazel/output_user_root/output_base/execroot/__main__/bazel-out/k8-fastbuild/bin/${KERNEL_DIR}/mgk_64_k61.user/scripts/dtc/dtc"
[ -x "${DTC}" ] || DTC=$(which dtc)

DTC_INCLUDES="-I${KERNEL_ROOT}/${KERNEL_DIR}/include \
    -I${KERNEL_ROOT}/${LINUX_KERNEL}/include \
    -I${KERNEL_ROOT}/${KERNEL_DIR}/arch/arm64/boot/dts \
    -I${KERNEL_ROOT}/${DTS_DIR} \
    -I${KERNEL_ROOT}/motorola/kernel/modules/drivers/channel_id"

mkdir -p "${TARGET_DIR}"

echo "Building DTBO from ${OVERLAY_DTS}..."
${CLANG} -E -nostdinc -undef -D__DTS__ -x assembler-with-cpp ${DTC_INCLUDES} \
    -o /tmp/scout-dtbo.dts.preprocessed "${KERNEL_ROOT}/${OVERLAY_DTS}"
${DTC} -@ -I dts -O dtb -o "${TARGET_DIR}/dtbo.img" /tmp/scout-dtbo.dts.preprocessed
rm -f /tmp/scout-dtbo.dts.preprocessed

ls -lh "${TARGET_DIR}/dtbo.img"
echo "DTBO build complete."
