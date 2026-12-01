# Recreating the build server

The original AWS build server was deleted on 2026-12-01. Everything needed to rebuild
the ROM is in git: this hub (manifest, patches, tools), the device/kernel/vendor repos
and the forks in github.com/motorola-scout.

## Machine
- Ubuntu 24.04, 32 vCPU / 64 GB RAM (c6a.8xlarge was used), ~600 GB disk.
- Add a 32 GB swapfile: SystemUI's KSP step was OOM-killed without it.
- Spot instances in ap-south-1 were reclaimed four times in one day. Use on-demand for
  release builds, or accept retries (`resume_on_boot.sh` restarts an interrupted build).
- Restrict SSH to your own IP; it changes when the home router restarts.

## Source
```
repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 --git-lfs
mkdir -p .repo/local_manifests && cp <hub>/manifest/scout.xml .repo/local_manifests/
repo sync -c -j16
```
The forks (frameworks/av, frameworks/base, Launcher3) come from the manifest. Patches
for repos without forks (Bluetooth, lineage-sdk) are applied with
`tools/apply_patches.sh` (or apply only those two directories).
Signing keys: restore `vendor/lineage-priv` from the private backup (never commit it).

## Build and release
- `tools/build_server/fixbuild.sh`: incremental GApps build (`SCOUT_GAPPS=true`).
- `tools/build_server/publish_release.sh`: build, upload to SourceForge from the server
  (key lent through ssh-agent forwarding), add the build to the Updater feed
  (github.com/motorola-scout/ota, LineageOS 24 list format).
- `tools/build_server/idle/`: stops the machine after 60 idle minutes
  (`/var/lib/scout-keepalive` keeps it up).
- Keep each release's target-files (publish_release.sh does) for incremental OTAs. The
  20261201 target-files are archived privately, not in git.

## Fast loop
`tools/scout-hotpush-setup.sh` once after each full install (disable-verity, reboot,
remount), then `tools/scout-hotpush.sh --restart <mode> <module>...`. The Updater refuses
to install while the remount overlay is active: `adb enable-verity && adb reboot` first.
