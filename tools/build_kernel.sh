#!/bin/bash
# build_kernel.sh — Self-healing kernel module build script for Motorola Edge 60 Fusion (scout)
# This script applies all necessary patches after repo sync to fix upstream bugs.
set -e
export PATH=~/bin:$PATH

echo "==========================================="
echo "STEP 1: SYNCING KERNEL MANIFEST"
echo "==========================================="
rm -rf ~/android/lineage/kernel/motorola

mkdir -p ~/scout_kernel
cd ~/scout_kernel

if [ ! -d .repo ]; then
    repo init -u https://github.com/FusionDroid/android_scout_kernel_manifest.git -b lineage-23.0 --quiet
fi
repo sync -c -j8 --force-sync

echo "==========================================="
echo "STEP 2: APPLYING ENVIRONMENT PATCHES"
echo "==========================================="

# --- Fix 1: kernel-6.1 symlink (Kleaf expects GKI at kernel-6.1, manifest puts it at common) ---
echo "[FIX 1] Creating kernel-6.1 symlink..."
rm -rf common/common   # Break any circular symlink loop
rm -rf kernel-6.1
ln -sf common kernel-6.1

# --- Fix 2: Missing BUILD.bazel in met_drv_v3/met_api (FusionDroid repo bug) ---
echo "[FIX 2] Injecting met_api/BUILD.bazel..."
mkdir -p vendor/mediatek/kernel_modules/met_drv_v3/met_api
cat > vendor/mediatek/kernel_modules/met_drv_v3/met_api/BUILD.bazel << 'EOF'
load("//build/bazel_mgk_rules:mgk_ko.bzl", "define_mgk_ko")

package(
    default_visibility = [
        "//visibility:public",
    ],
)

define_mgk_ko(
    name = "met_api_v3_cus",
    srcs = glob([
        "**/*.c",
        "**/*.h",
        "**/Kbuild",
        "**/Makefile",
    ]),
    outs = [
        "met_api_v3_cus.ko",
    ],
)

define_mgk_ko(
    name = "met_api_v3_int",
    srcs = glob([
        "**/*.c",
        "**/*.h",
        "**/Kbuild",
        "**/Makefile",
    ]),
    outs = [
        "met_api_v3_int.ko",
    ],
)
EOF

# --- Fix 3: Missing BUILD.bazel in met_drv_v3 parent (FusionDroid repo bug) ---
echo "[FIX 3] Injecting met_drv_v3/BUILD.bazel..."
cat > vendor/mediatek/kernel_modules/met_drv_v3/BUILD.bazel << 'EOF'
load("//build/bazel_mgk_rules:mgk_ko.bzl", "define_mgk_ko")

package(
    default_visibility = [
        "//visibility:public",
    ],
)

define_mgk_ko(
    name = "met_drv_v3",
    srcs = glob([
        "**/*.c",
        "**/*.h",
        "**/Kbuild",
        "**/Makefile",
    ]),
    outs = [
        "met.ko",
    ],
    deps = [
        "//vendor/mediatek/kernel_modules/met_drv_v3/met_api:met_api_v3_cus",
    ],
)

define_mgk_ko(
    name = "met_drv_v3_default",
    srcs = glob([
        "**/*.c",
        "**/*.h",
        "**/Kbuild",
        "**/Makefile",
    ]),
    outs = [
        "met.ko",
    ],
    deps = [
        "//vendor/mediatek/kernel_modules/met_drv_v3/met_api:met_api_v3_int",
    ],
)
EOF

# --- Fix 4: CONFIG_NTFS3_FS=m (ntfs3.ko expected by mgk_modules.bzl but not enabled in scout config) ---
echo "[FIX 4] Enabling CONFIG_NTFS3_FS=m in scout config overlays..."
SCOUT_CONFIG="kernel_device_modules-6.1/arch/arm64/configs/ext_config/moto-mgk_64_k61-scout.config"
DEBUG_CONFIG="kernel_device_modules-6.1/arch/arm64/configs/ext_config/debug-mgk_64_k61-scout.config"
if ! grep -q "CONFIG_NTFS3_FS=m" "$SCOUT_CONFIG" 2>/dev/null; then
    echo "CONFIG_NTFS3_FS=m" >> "$SCOUT_CONFIG"
fi
if ! grep -q "CONFIG_NTFS3_FS=m" "$DEBUG_CONFIG" 2>/dev/null; then
    echo "CONFIG_NTFS3_FS=m" >> "$DEBUG_CONFIG"
fi

# --- Fix 5: Patch mgk.bzl to accept dtb_files parameter (argument mismatch bug) ---
echo "[FIX 5] Patching mgk.bzl dtb_files parameter..."
python3 -c "
with open('build/bazel_mgk_rules/mgk.bzl', 'r') as f:
    content = f.read()
if 'dtb_files' not in content:
    content = content.replace('symbol_list):', 'symbol_list, dtb_files = None):')
    with open('build/bazel_mgk_rules/mgk.bzl', 'w') as f:
        f.write(content)
    print('  -> Patched successfully.')
else:
    print('  -> Already patched.')
"

# --- Fix 6: Unconditional compilation wrapper patch for msync2_frd ---
echo "[FIX 6] Patching msync2_frd_cus build to compile unconditionally..."
python3 -c "
with open('vendor/mediatek/kernel_modules/msync2_frd_cus/build/Kbuild', 'r') as f:
    content = f.read()

old_block = '''ifeq (\$?(CONFIG_MTK_FPSGO_V3),m)
obj-m += msync2_frd.o
msync2_frd-y += src/msync2_main.o
msync2_frd-y += src/mtk_disp_msync.o
always-y += src/.mtk_disp_msync.o.cmd
endif'''

new_block = '''obj-m += msync2_frd.o
msync2_frd-y += src/msync2_main.o
msync2_frd-y += src/mtk_disp_msync.o
always-y += src/.mtk_disp_msync.o.cmd'''

if old_block in content:
    content = content.replace(old_block, new_block)
    with open('vendor/mediatek/kernel_modules/msync2_frd_cus/build/Kbuild', 'w') as f:
        f.write(content)
    print('  -> msync2_frd conditional wrapper stripped.')
else:
    # Handle regex match in case of subtle formatting
    import re
    content_new = re.sub(r'ifeq\s*\(\$\(CONFIG_MTK_FPSGO_V3\),m\)\s*obj-m\s*\+=\s*msync2_frd\.o', 'obj-m += msync2_frd.o', content)
    # Also clean up the matching endif
    content_new = content_new.replace('always-y += src/.mtk_disp_msync.o.cmd\nendif', 'always-y += src/.mtk_disp_msync.o.cmd')
    if content_new != content:
        with open('vendor/mediatek/kernel_modules/msync2_frd_cus/build/Kbuild', 'w') as f:
            f.write(content_new)
        print('  -> msync2_frd Kbuild patched with regex.')
    else:
        print('  -> msync2_frd Kbuild already patched.')
"

# --- Fix 7: Guard MIN/MAX macro redefinitions in driver sources (causes -Werror,-Wmacro-redefined) ---
echo "[FIX 7] Injecting MIN/MAX guards across all driver source files..."
# Make sure patch_min_max.py is in the workspace
cp ~/scout_kernel/patch_min_max.py ./ 2>/dev/null || true
python3 patch_min_max.py kernel_device_modules-6.1
python3 patch_min_max.py vendor/mediatek/kernel_modules
python3 patch_min_max.py motorola/kernel/modules

# --- Fix 8: Apply local build.sh (scout config overlay instead of cybert) ---
echo "[FIX 8] Applying custom build.sh overlay..."
cp ~/scout_build/local_files/build.sh ~/scout_kernel/build.sh
chmod +x build.sh

echo ""
echo "==========================================="
echo "STEP 3: VERIFYING ENVIRONMENT"
echo "==========================================="
echo "  dtc:     $(which dtc) ($(dtc --version 2>&1 | head -1))"
echo "  clang:   $(ls prebuilts/clang/host/linux-x86/clang-r487747c/bin/clang 2>/dev/null && echo 'OK' || echo 'MISSING')"
echo "  java:    $(ls prebuilts/jdk/jdk11/linux-x86/bin/java 2>/dev/null && echo 'OK' || echo 'MISSING')"
echo "  bazel:   $(ls build/kernel/kleaf/bazel.sh 2>/dev/null && echo 'OK' || echo 'MISSING')"
echo "  symlink: $(readlink kernel-6.1)"
echo "  disk:    $(df -h / | tail -1 | awk '{print $4}') free"
echo "  ram:     $(free -h | grep Mem | awk '{print $7}') available"
echo "  swap:    $(free -h | grep Swap | awk '{print $2}')"
echo ""

echo "==========================================="
echo "STEP 4: COMPILING KERNEL MODULES VIA KLEAF"
echo "==========================================="
./build.sh

# --- Copy generated autoconf.h for DTB build fallback if needed ---
echo "Copying generated autoconf.h for potential DTS preprocessor dependencies..."
mkdir -p kernel-6.1/include/generated
cp out/target/product/scout/obj/KLEAF_OBJ/bazel/output_user_root/output_base/execroot/__main__/bazel-out/k8-fastbuild/bin/kernel_device_modules-6.1/mgk_64_k61.user_config/out_dir/include/generated/autoconf.h kernel-6.1/include/generated/autoconf.h 2>/dev/null || true

echo ""
echo "==========================================="
echo "STEP 5: VERIFYING AND DEPLOYING OUTPUTS"
echo "==========================================="
DIST_OUT="out/target/product/scout/obj/KLEAF_OBJ/dist"
TARGET_DIR="/home/ubuntu/android/lineage/device/motorola/scout/prebuilts"

# Ensure device and vendor directories are set up in Lineage ROM tree
mkdir -p ~/android/lineage/device/motorola ~/android/lineage/vendor/motorola
rm -rf ~/android/lineage/device/motorola/scout ~/android/lineage/vendor/motorola/scout
cp -r ~/scout_build/local_files/device_motorola_scout ~/android/lineage/device/motorola/scout
cp -r ~/scout_build/local_files/vendor_motorola_scout ~/android/lineage/vendor/motorola/scout

mkdir -p ${TARGET_DIR}/modules

if [ -f "${DIST_OUT}/abi/Image.gz" ]; then
    echo "✔ Image.gz compiled successfully!"
    cp ${DIST_OUT}/abi/Image.gz ${TARGET_DIR}/
fi

if [ -f "${DIST_OUT}/dtbs/mt6878.dtb" ]; then
    echo "✔ mt6878.dtb compiled successfully!"
    cp ${DIST_OUT}/dtbs/mt6878.dtb ${TARGET_DIR}/dtb
fi

# Copy vendor kernel modules from Bazel staging (real files, not broken runfiles symlinks)
BAZEL_BASE="out/target/product/scout/obj/KLEAF_OBJ/bazel/output_user_root/output_base/execroot/__main__/bazel-out/k8-fastbuild/bin/kernel_device_modules-6.1"
MODULES_STAGING="${BAZEL_BASE}/mgk_64_k61_modules.user/staging"
MODULES_UNSTRIPPED="${BAZEL_BASE}/mgk_64_k61_modules.user/unstripped"

copied_count=0
if [ -d "${MODULES_STAGING}" ]; then
    echo "✔ Copying vendor modules from Bazel staging tree..."
    while IFS= read -r -d '' ko; do
        cp -f "${ko}" "${TARGET_DIR}/modules/$(basename "${ko}")"
        copied_count=$((copied_count + 1))
    done < <(find "${MODULES_STAGING}" -name "*.ko" -type f -print0)
elif [ -d "${MODULES_UNSTRIPPED}" ]; then
    echo "✔ Fallback: copying from unstripped modules directory..."
    for ko in "${MODULES_UNSTRIPPED}"/*.ko; do
        [ -f "${ko}" ] || continue
        cp -f "${ko}" "${TARGET_DIR}/modules/"
        copied_count=$((copied_count + 1))
    done
else
    echo "❌ No compiled vendor modules found in Bazel output."
fi
echo "✔ Copied ${copied_count} kernel modules to device tree."

# Generate modules.load for BOARD_VENDOR_KERNEL_MODULES_LOAD
if [ "${copied_count}" -gt 0 ]; then
    ls -1 "${TARGET_DIR}/modules/"*.ko | xargs -n1 basename > "${TARGET_DIR}/modules.load"
    echo "✔ Generated modules.load (${copied_count} entries)"
fi

# Verify final prebuilt binaries
if [ -f "${TARGET_DIR}/Image.gz" ] && [ -f "${TARGET_DIR}/dtb" ]; then
    ls -lh ${TARGET_DIR}/Image.gz ${TARGET_DIR}/dtb
    echo "=== Deployed Modules ==="
    find ${TARGET_DIR}/modules/ -name "*.ko" | wc -l
    echo "✔ DEPLOYMENT AND BUILD SUCCEEDED!"
else
    echo "❌ Build did not produce expected outputs in ROM tree."
    exit 1
fi
