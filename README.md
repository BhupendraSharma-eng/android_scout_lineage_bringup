# Scout LineageOS 23.2 Bring-up

LineageOS device bring-up for **Motorola Edge 60 Fusion** (codename `scout`, Indian variant `scout_g`, MediaTek mt6878).

**Repository:** https://github.com/BhupendraSharma-eng/android_scout_lineage_bringup

This repository archives our development work: device tree, vendor makefiles, build tooling, kernel patches, and documented findings. The goal is to upstream improvements to [FusionDroid](https://github.com/FusionDroid) via pull requests once the ROM boots.

## Repository layout

| Path | LineageOS path | Purpose |
|------|----------------|---------|
| `android_device_motorola_scout/` | `device/motorola/scout` | Device tree (BoardConfig, fstab, sepolicy stub) |
| `android_vendor_motorola_scout/` | `vendor/motorola/scout` | Vendor makefiles + `proprietary-files.txt` (blobs extracted locally) |
| `manifest/scout.xml` | `.repo/local_manifests/scout.xml` | Extra repos (kernel, hardware/mediatek, hardware/motorola) |
| `tools/` | — | Build, extract, deploy, and patch scripts |
| `patches/` | — | Kernel manifest patches for Kleaf/Bazel build |
| `docs/` | — | Status, findings, upstream contribution guide |

## Build server access (persistent SSH)

Use the helper scripts instead of raw `ssh` — they keep a **multiplexed master connection** open for 24 hours (fast repeated commands) and auto-update the public IP in `~/.ssh/config`.

```bash
# Once per session (or after laptop sleep / IP change):
./tools/scout-connect.sh

# Run commands (reuses master connection):
./tools/scout-exec.sh 'tail -20 ~/scout_build/recovery_build.log'
./tools/scout-exec.sh 'bash ~/scout_build/build_recovery.sh'

# Optional: direct ssh alias
ssh scout-build

# Close master when done:
./tools/scout-disconnect.sh
```

**Tailscale (stable IP, no SG updates):** Server is `100.74.30.120` on your tailnet. With Tailscale running on your Mac, `scout-connect.sh` prefers `ssh scout-build-ts` automatically.

**Public IP changes:** After EC2 restart, run `aws login` then `scout-connect.sh` (updates SG + `.scout-host`), or set `SCOUT_PUBLIC_IP=1.2.3.4`.


```bash
# 1. Sync LineageOS 23.2
repo init -u https://github.com/LineageOS/android.git -b lineage-23.2
repo sync -c -j$(nproc)

# 2. Copy local manifest
cp manifest/scout.xml .repo/local_manifests/scout.xml
repo sync -c -j$(nproc)

# 3. Install device + vendor trees
cp -r android_device_motorola_scout device/motorola/scout
cp -r android_vendor_motorola_scout vendor/motorola/scout

# 4. Extract blobs from stock firmware (see tools/extract_all_blobs.sh)
# 5. Build kernel (see tools/build_kernel.sh)
# 6. Deploy prebuilts (see tools/deploy_prebuilts.sh)
# 7. Build recovery
source build/envsetup.sh
lunch lineage_scout trunk_staging userdebug
mka recoveryimage
```

## What is intentionally not in git

- **SSH keys** (`*.pem`)
- **Proprietary blobs** (`vendor/.../proprietary/`) — extract from stock `SCOUT_G` firmware
- **Kernel prebuilts** (`Image.gz`, `dtb`, `dtbo.img`, `modules/`) — built/deployed via scripts
- **Full kernel source trees** — cloned via `scout.xml`

## Target

- **ROM:** LineageOS 23.2 (`lineage_scout-trunk_staging-userdebug`)
- **Stock firmware:** `SCOUT_G_SYS_W1VCS36H.14-20-19-4`
- **Platform:** MediaTek mt6878, GKI kernel 6.1, dynamic partitions (erofs)

## Upstreaming

See [docs/CONTRIBUTING-TO-FUSIONDROID.md](docs/CONTRIBUTING-TO-FUSIONDROID.md) for how to split this work into PRs against FusionDroid repos.

## License

Device/vendor trees: Apache-2.0 (see file headers). Scripts: same unless noted.
