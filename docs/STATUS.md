# Project status (June 2026)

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
