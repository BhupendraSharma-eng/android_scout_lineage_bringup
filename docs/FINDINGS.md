# Technical findings

## lineage-24.0 / A171VCH.41-15 (November 2026)

- **Mixed stock build:** `vbmeta` shows vendor/boot/dtbo/dlkm from `scout_g_hal:14`, system/product from `scout_g_sys:17`.
  Vendor is board API 34 and has no VNDK copy of its own, so the system must ship the **VNDK v34 APEX**
  (`PRODUCT_EXTRA_VNDK_VERSIONS := 34`; `prebuilts/vndk/v34` is in the lineage-24.0 manifest).
- **Super is 14495514624 bytes, group `main`** (the 23.2 tree used 9126805504 / `motorola_dynamic_partitions`,
  copied from `lyriq`, and left `vendor`/`vendor_dlkm` out of the partition list).
- **64-bit only:** `ro.product.cpu.abilist32` is empty, `ro.zygote=zygote64`. `vendor/lib` has 17 unused 32-bit
  leftovers; they must not be in the blob list (extract-utils would emit 32-bit modules).
- **Boot images:** header v4; kernel-only `boot`, ramdisk in `init_boot`; `vendor_boot` has two ramdisk fragments
  (default + `recovery`). Addresses: kernel 0x40000000, ramdisk 0x66f00000, tags/dtb 0x47c80000.
  mkbootimg flag is `--header_version` (the 23.2 tree used `--header-version`).
- **Do not `setprop ro.*` in init** (23.2 `init.scout.rc`): read-only properties are already set by then.
- **Wi-Fi:** official LineageOS `hardware/mediatek` (lineage-24.0) provides `libwifi-hal-mediatek`, `wlan_assistant`,
  `wpa_supplicant.conf` — the FusionDroid gap noted below does not apply.
- **SenseTime/Megvii:** the fingerprint trustlet `mcRegistry/03020000000000000000000000000000.tabin` embeds the Megvii
  fingerprint SDK; needed for the sensor, but the extracted vendor tree must stay private.
- **simg2img** takes the sparse chunks as separate arguments in flash order (`flashfile.xml`); `unzip` once produced a
  0-byte chunk here, so always verify the MD5s from `flashfile.xml`.
- **erofs without root:** Fedora `erofs-utils` + `intel-qpl` RPMs unpacked locally give `fsck.erofs --extract`.
- **extract-files.py modifies the dump:** with a system-as-root dump it moves `system/system` around in place —
  run it on a disposable copy, never on symlinks to the only extracted copy.

---

# Earlier findings (LineageOS 23.2 / FusionDroid)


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
