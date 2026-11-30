# Motorola Edge 60 Fusion (`scout`) — LineageOS bring-up hub

Everything needed to build a custom ROM for the **Motorola Edge 60 Fusion** (codename `scout`, XT2503,
MediaTek Dimensity 7400 / `mt6878`) on stock firmware **A171VCH.41-15**.

> **Branches:** `lineage-24.0` (this branch) is the working LineageOS 24.0 (Android 17) bring-up.
> `main` keeps the earlier LineageOS 23.2 / FusionDroid / Kleaf-kernel experiments.

## Repositories

| Repository | Path in the source tree | Visibility | What |
|---|---|---|---|
| [android_device_motorola_scout](https://github.com/BhupendraSharma-eng/android_device_motorola_scout) | `device/motorola/scout` | public | Device tree: board/product config, sepolicy, init, overlays, VINTF, blob lists, extract-utils scripts |
| [android_device_motorola_scout-kernel](https://github.com/BhupendraSharma-eng/android_device_motorola_scout-kernel) | `device/motorola/scout-kernel` | private | Stock prebuilt GKI kernel, `boot.img`, DTB, DTBO, modules, `vendor_dlkm`/`system_dlkm` images |
| [proprietary_vendor_motorola_scout](https://github.com/BhupendraSharma-eng/proprietary_vendor_motorola_scout) | `vendor/motorola/scout` | private | Vendor blobs + A/B firmware images (Git LFS for files over 95 MB) |
| [android_frameworks_base](https://github.com/BhupendraSharma-eng/android_frameworks_base) `lineage-24.0-scout` | `frameworks/base` | public fork | Optical UDFPS (Moto panel illumination, pointer events, zero-tap wake), Moto Dolby AudioService methods |
| [android_frameworks_av](https://github.com/BhupendraSharma-eng/android_frameworks_av) `lineage-24.0-scout` | `frameworks/av` | public fork | Dolby DAP / spatializer handling, A2DP spatializer handoff, head pose forwarding |
| [android_packages_apps_Launcher3](https://github.com/BhupendraSharma-eng/android_packages_apps_Launcher3) `lineage-24.0-scout` | `packages/apps/Launcher3` | public fork | Home settings scrolling fix |
| this repo | — | public | Local manifest, patch series, tools, build scripts, docs, install guide |

Shared, unmodified upstream repos: LineageOS `hardware/mediatek`, `hardware/motorola`,
`device/mediatek/sepolicy_vndr` (`lineage-24.0`), and MindTheGapps `vendor/gapps` (`cinnamonbun`).
Kernel source: [MotorolaMobilityLLC/kernel-mtk](https://github.com/MotorolaMobilityLLC/kernel-mtk), tag `MMI-A171VCH.41-15`
(the build uses the stock prebuilt kernel, unmodified).

## Building LineageOS 24.0

```bash
repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 --git-lfs
mkdir -p .repo/local_manifests
curl -o .repo/local_manifests/scout.xml \
  https://raw.githubusercontent.com/BhupendraSharma-eng/android_scout_lineage_bringup/lineage-24.0/manifest/scout.xml
gh auth setup-git            # the kernel and vendor repos are private
repo sync -c -j$(nproc)

source build/envsetup.sh
breakfast scout
mka bacon                    # vanilla
SCOUT_GAPPS=true mka bacon   # with MindTheGapps (after `m installclean`)
```

Release builds are signed with your own keys in `vendor/lineage-priv/keys` (never committed;
see the LineageOS "Signing builds" wiki). Keep the same keys for every build, or OTA updates over an
existing install fail. `tools/build_server/release.sh` builds both variants and writes zips, fastboot
images and `SHA256SUMS`.

## Porting to another ROM

- **LineageOS-based ROMs:** use the same manifest. If the ROM ships its own `frameworks/base`, `frameworks/av`
  or Launcher, drop the matching `remove-project`/`project` pair and apply the series instead:
  `tools/apply_patches.sh <source-tree>` (runs `git am -3` on `patches/lineage-24.0/<repo>/`).
- Rename `lineage_scout.mk` / `AndroidProducts.mk` and the `vendor/lineage` includes to the ROM's product
  makefile conventions.
- No blob access? Regenerate both private repos from the stock fastboot zip:
  - kernel: `tools/extract_stock_prebuilts.sh <stock.zip> device/motorola/scout` (writes `prebuilts/`, which
    the device tree uses when `device/motorola/scout-kernel` is missing)
  - vendor: `(cd device/motorola/scout && ./extract-files.py /path/to/dump-copy)`. extract-files rearranges
    the dump in place, so use a throwaway copy.
  - after a firmware update, regenerate the blob list with `tools/gen_blobs.py` and check it with
    `tools/validate_blobs.py`.

## Layout of this repo

| Path | What |
|---|---|
| `manifest/scout.xml` | Local manifest for all repos above |
| `patches/lineage-24.0/` | `git format-patch` series of every platform change (same commits as the forks) |
| `patches/*.patch` | Kernel manifest patches from the 23.2 Kleaf work (unused on 24.0) |
| `tools/build_server/` | `build.sh` (bring-up userdebug), `release.sh` (both release variants), `images.sh` (images only) |
| `tools/` | Prebuilt/blob extraction, blob-list generator, flashing helpers, AWS build server access |
| `docs/` | Status, findings, roadmap |
| `INSTALL-lineage-24.0.md` | End-user install guide |

## Never committed

SSH keys (`*.pem`), signing keys (`vendor/lineage-priv`), `*.img` in this repo, logs, and personal device data.

## Target

- **ROM:** LineageOS 24.0 (`lineage_scout-userdebug`)
- **Stock firmware:** `A171VCH.41-15` (`XT2503-2`, RETIN); vendor is an Android 14 HAL build (board API 34)
- **Platform:** MediaTek mt6878, 64-bit only, GKI 6.1, Virtual A/B, dynamic partitions (erofs)

## License

Device tree and scripts: Apache-2.0 (see file headers). Blobs and kernel prebuilts belong to Motorola,
MediaTek and their licensors.
