# Project status (November 2026, branch `lineage-24.0`)

Target: LineageOS 24.0, stock firmware **A171VCH.41-15** (`XT2503-2`, RETIN, cid 50). Device unit: SKU `d`
(dual SIM, no NFC), bootloader **still locked** (`ro.boot.flash.locked=1`). Nothing has been built or flashed yet.

## Done (verified without the phone)

### Firmware
- Stock fastboot zip: all 69 images match `flashfile.xml` MD5s; super rebuilt from 41 sparse chunks
- Exact layout from LP metadata: super 14495514624, group `main` 14493417472; boot/vendor_boot 64 MiB, init_boot/dtbo 8 MiB
- Vendor/boot are an **Android 14 HAL build** (board API 34); system/product are Android 17

### Device tree (`android_device_motorola_scout/`)
- Rebuilt on the official LineageOS Motorola MediaTek model (`lyriq`): stock GKI kernel + DTB/DTBO as prebuilts,
  217 first-stage modules with stock load order, stock vendor_dlkm/system_dlkm images
- Load addresses/cmdline from stock vendor_boot; 64-bit only; Virtual A/B; erofs
- `init/` (21 stock init modules, ueventd, fstab, recovery rc), `sku/` (6 ODM SKUs), `config.fs` (stock AIDs)
- SELinux from `device/mediatek/sepolicy_vndr`; Wi-Fi via LineageOS `hardware/mediatek` (`libwifi-hal-mediatek`)
- `libshims/aee`: no-op `libaed` for a system_ext NN library whose dependency is absent on stock

### Blobs
- `proprietary-files.txt`: **3106 entries** generated from the full stock vendor + MediaTek IMS/VT/NN system_ext parts
  (`tools/gen_blobs.py`); ELF dependencies resolved (only `libaed` was missing, now shimmed)
- `proprietary-firmware.txt`: 18 A/B firmware images, SHA-1 pinned (preloader/efuse deliberately excluded)
- `extract-files.py` (lineage-24.0 extract-utils) with fixups for renamed libs; a full extraction run against the
  stock dump succeeded (all pins matched, all fixups applied, 3106 files, generated `Android.bp` deps all resolvable)
- `tools/extract_stock_prebuilts.sh` regenerates `prebuilts/` from the zip (output identical to manual extraction)

## Next
1. Sync lineage-24.0 on the AWS build server and run the first `mka bacon`; fix build errors
2. Unlock bootloader, boot recovery from vendor_boot, then the ROM; collect logcat/dmesg
3. Device SELinux policy, decompiled source overlays, Moto touch/fingerprint/haptics extras
4. Optional: move thermal/power to source HALs once `thermal_info_config.json` / `powerhint.json` can be tested

---

# Earlier status (June 2026, LineageOS 23.2 / FusionDroid, branch `main`)


## Completed

### Infrastructure
- AWS build server (m6i.2xlarge, ap-south-1)
- LineageOS 23.2 tree synced with `scout.xml` local manifest

### Kernel (GKI / Kleaf)
- Kernel builds via Bazel/Kleaf
- `Image.gz`, `mt6878.dtb`, **634 vendor modules** + `modules.load` deployable to device prebuilts
- Kernel patches in `patches/` for FusionDroid kernel repos

### Device tree
- `BoardConfig.mk`: mt6878, dynamic partitions, GKI recovery (`BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT`), AVB disabled for bring-up
- Stock `fstab.mt6878` from vendor partition (147 lines)
- `Android.bp` Soong namespace
- `lunch lineage_scout trunk_staging userdebug` works

### Firmware / blobs
- Stock zip extracted; `super.img` reassembled from 29 sparse chunks
- Logical partitions unpacked (`vendor_a.img`, etc.) via Python `lpunpack`
- Vendor mounted with `erofsfuse`; **746 blobs** extracted
- `proprietary-files.txt` expanded to **779 entries**
- `scout-vendor-blobs.mk` generated (746 `PRODUCT_COPY_FILES`)

## In progress / blocked

### Recovery image build
Soong bootstrap fails on **vendor_available dependency chain** in AOSP 16 external libs:

```
libjxl → libhwy, libskia_skcms
libdng_sdk → xmp_toolkit_sdk → zuid_md5
```

**Mitigation in progress:** `tools/soong_patch_loop.sh` patches `external/` deps iteratively. Do **not** patch `system/`/`hardware/qcom/` (conflicts with `vendor: true`).

### Not yet started
- Flash recovery to physical device
- Full ROM build (`brunch`)
- Functional bring-up (Wi-Fi, RIL, audio, camera)
- Wi-Fi HAL: FusionDroid ships `libwifi-hal-wrapper`, not `libwifi-hal-mediatek`

## Recovery-first config note

`device.mk` / `BoardConfig.mk` may be trimmed for recovery builds (no vendor image, no blob inherit). Re-enable full config for `brunch` phase.
