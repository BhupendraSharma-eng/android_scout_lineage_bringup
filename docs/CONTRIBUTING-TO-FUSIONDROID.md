# Contributing findings to FusionDroid

FusionDroid maintains scout-related repos (kernel manifest, `hardware/motorola`, `hardware/mediatek`, sepolicy). There is **no** public `android_device_motorola_scout` repo under FusionDroid yet — device/vendor trees here are candidates for **new repos** or PRs to whichever upstream hosts scout.

## Recommended PR split

### 1. `android_device_motorola_scout` (new or fork)
**Source:** `android_device_motorola_scout/`

Include:
- `BoardConfig.mk`, `device.mk`, `lineage_scout.mk`, `AndroidProducts.mk`, `Android.bp`
- Stock `fstab.mt6878`, `init.scout.rc`, sepolicy stub
- `proprietary-files.txt`, `extract-files.sh`
- `prebuilts/` layout documented (binaries built separately)

### 2. `android_vendor_motorola_scout` (new or fork)
**Source:** `android_vendor_motorola_scout/`

Include:
- `scout-vendor.mk`, `scout-vendor-blobs.mk`, `Android.bp`, `BoardConfigVendor.mk`
- `proprietary-files.txt`

**Exclude:** `proprietary/` blob binaries (copyright; user extracts from stock ROM).

### 3. Kernel / manifest (existing FusionDroid repos)
**Source:** `patches/`, `tools/build_kernel.sh`, `tools/deploy_prebuilts.sh`

PR kernel build fixes and module deployment (Bazel `staging/` path for `.ko` files).

### 4. `hardware_motorola` / `hardware_mediatek`
Document HAL name mismatches (`libwifi-hal-wrapper` vs framework `libwifi-hal-mediatek`).

### 5. AOSP / Lineage external patches (if upstream accepts)
**Source:** `tools/patch_vendor_dep_chain.py`, `tools/soong_patch_loop.sh`

Minimal `vendor_available` additions in `external/google-highway`, `external/skia`, `external/XMP-Toolkit-SDK` for Soong on Android 16.

## PR checklist

- [ ] Recovery boots on `scout_g` hardware
- [ ] No proprietary blobs in git
- [ ] `README` with extract/build steps
- [ ] Branch: `lineage-23.2`
- [ ] Signed-off-by on commits

## Fork workflow

```bash
# Example: create device repo under your account first
gh repo create YOUR_USER/android_device_motorola_scout --public --source=android_device_motorola_scout

# Later, open PR to FusionDroid when they accept scout device tree
gh pr create --repo FusionDroid/android_device_motorola_scout --head YOUR_USER:lineage-23.2
```

Coordinate with FusionDroid maintainers before opening PRs — scout may still be private WIP on their side.
