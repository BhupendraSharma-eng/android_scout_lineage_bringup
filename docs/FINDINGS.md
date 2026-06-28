# Technical findings

## Firmware layout (Motorola CFC, scout_g)

- Firmware ships as **sparse `super.img` chunks** (`super.img_sparsechunk.0..28`), not standalone `vendor.img`
- Reassemble: `simg2img super.img_sparsechunk.* super.img`
- Unpack: Python [lpunpack](https://github.com/unix3dgforce/lpunpack) (pip package unavailable)
- Vendor partition: **erofs** — use `erofsfuse` to mount; `extract.erofs` not in Ubuntu 22.04 `erofs-utils`

## Kernel modules

- Bazel puts real `.ko` files in `.../mgk_64_k61_modules.user/staging/`, not runfiles symlinks
- `build_kernel.sh` must `find` staging dir; runfiles copies yield 0 modules

## LineageOS 23.2 lunch

```
lunch lineage_scout trunk_staging userdebug
```

Requires `core_64_bit.mk`, `TARGET_COPY_OUT_*` for dynamic partitions, `AndroidProducts.mk` with `trunk_staging` in `COMMON_LUNCH_CHOICES`.

## GKI recovery

Cannot use `BOARD_USES_RECOVERY_AS_BOOT` with `BOARD_USES_GENERIC_KERNEL_IMAGE`. Use:

```
BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT := true
```

## Wi-Fi HAL

`BOARD_WLAN_DEVICE := MediaTek` expects `libwifi-hal-mediatek`. FusionDroid `hardware/mediatek` provides `libwifi-hal-wrapper` only. Defer Wi-Fi board config until HAL mapping is fixed.

## Soong vendor_available (Android 16 / Baklava)

Modules with `vendor_available: true` require all dependencies to support vendor variants. Affected chain includes `libjxl`, `libdng_sdk`, and deps in `external/`.

**Do not** add `vendor_available` to modules that already have `vendor: true` — Soong error:

```
vendor_available doesn't make sense at the same time as vendor: true
```

Patch only `external/` cc_library deps; use iterative loop in `tools/soong_patch_loop.sh`.

## AVB

For initial bring-up: `BOARD_AVB_ENABLE := false` in `BoardConfig.mk`.

## DTBO

Stock `dtbo.img` from firmware preferred over building from DTS (`scout_evb/cust.dtsi` missing in kernel tree).
