#!/bin/bash
# deploy_prebuilts.sh — Deploy kernel Image.gz, dtb, modules, and dtbo without full rebuild
set -e

KERNEL_ROOT="${HOME}/scout_kernel"
LINEAGE_ROOT="${HOME}/android/lineage"
DEVICE_DIR="${LINEAGE_ROOT}/device/motorola/scout"
TARGET_DIR="${DEVICE_DIR}/prebuilts"
DIST_OUT="${KERNEL_ROOT}/out/target/product/scout/obj/KLEAF_OBJ/dist"
BAZEL_BASE="${KERNEL_ROOT}/out/target/product/scout/obj/KLEAF_OBJ/bazel/output_user_root/output_base/execroot/__main__/bazel-out/k8-fastbuild/bin/kernel_device_modules-6.1"

echo "=== Deploying kernel prebuilts ==="
mkdir -p "${TARGET_DIR}/modules"

[ -f "${DIST_OUT}/abi/Image.gz" ] && cp -f "${DIST_OUT}/abi/Image.gz" "${TARGET_DIR}/"
[ -f "${DIST_OUT}/dtbs/mt6878.dtb" ] && cp -f "${DIST_OUT}/dtbs/mt6878.dtb" "${TARGET_DIR}/dtb"

copied=0
if [ -d "${BAZEL_BASE}/mgk_64_k61_modules.user/staging" ]; then
    while IFS= read -r -d '' ko; do
        cp -f "${ko}" "${TARGET_DIR}/modules/$(basename "${ko}")"
        copied=$((copied + 1))
    done < <(find "${BAZEL_BASE}/mgk_64_k61_modules.user/staging" -name "*.ko" -type f -print0)
fi

if [ "${copied}" -gt 0 ]; then
    ls -1 "${TARGET_DIR}/modules/"*.ko | xargs -n1 basename > "${TARGET_DIR}/modules.load"
fi

echo "Image.gz: $([ -f ${TARGET_DIR}/Image.gz ] && echo OK || echo MISSING)"
echo "dtb:      $([ -f ${TARGET_DIR}/dtb ] && echo OK || echo MISSING)"
echo "dtbo:     $([ -f ${TARGET_DIR}/dtbo.img ] && echo OK || echo MISSING)"
echo "modules:  ${copied}"
ls -lh "${TARGET_DIR}/" 2>/dev/null
