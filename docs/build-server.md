# Recreating the build server

The original AWS build server was deleted on 2026-12-01. The hub contains the manifest,
patches and tools. The device, kernel and vendor repos and the platform forks are under
`github.com/motorola-scout`.

## Machine

- Ubuntu 24.04, 32 vCPU / 64 GB RAM and about 600 GB disk. A c6a.8xlarge was used.
- Add a 32 GB swapfile. SystemUI's KSP step was OOM-killed without it.
- Prefer on-demand for the release build. `resume_on_boot.sh` can restart an interrupted build.
- Restrict SSH to the builder's IP.

## Source

```sh
repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 --git-lfs
SCOUT_HUB=/path/to/android_scout_lineage_bringup
mkdir -p .repo/local_manifests
cp "$SCOUT_HUB/manifest/scout.xml" .repo/local_manifests/
repo sync -c -j16
```

The manifest selects the frameworks/av, frameworks/base and Launcher3 forks. Apply the
Bluetooth and lineage-sdk series from `patches/lineage-24.0/` with `git am -3` in their
respective repos. Restore the existing private `vendor/lineage-priv` setup. Keep the
same OTA, APK and APEX signing configuration used for the previous Scout GApps build.

## Build and qualify the GApps user OTA

1. Copy the updated scripts from `tools/build_server/` to `~/scout_build/` on the builder.
2. Run `bash ~/scout_build/verify_policy.sh`. Require `USER POLICY OK` and review
   `~/scout_build/sepolicy.log`. This compiles system and recovery policy and runs the
   platform neverallow tests for the user variant.
3. Run `bash ~/scout_build/release.sh` to build and stage the full OTA, matching
   fastboot images and checksums under `~/release/gapps/`. The script uses
   `fixbuild.sh`, which selects user explicitly, cleans installed artifacts from
   earlier build variants and checks the effective default release certificate.
4. Verify the staged checksums. Archive the matching `*-target_files.zip` from
   `out/target/product/scout/obj/PACKAGING/target_files_intermediates/` and a pinned
   `repo manifest -r` privately. Compare OTA, APK and APEX trust with the 20261201 target-files.
   Preserve the archived target-files for future incremental OTA validation.
5. Test the full staged OTA from 20261201 GApps userdebug on a spare XT2503-2 before
   publishing. Check both slots, preserved encrypted data, matching signatures,
   ordinary ADB authorization, recovery sideload, successful boot and snapshot merge.
   Qualify KernelSU after this baseline. Publish the same tested bytes using
   `tools/build_server/publish_release.sh`, which uploads the staged files and updates
   the Updater feed.

Equivalent build selection for a manual session:

```sh
unset WITH_ADB_INSECURE SELINUX_IGNORE_NEVERALLOWS
export SCOUT_GAPPS=true
source build/envsetup.sh
breakfast scout user
get_build_var TARGET_BUILD_VARIANT  # user
m installclean && mka bacon target-files-package
```

`brunch scout user` selects the same variant and runs `mka bacon`.
LineageOS's `breakfast scout` defaults to userdebug. For explicit `lunch`, use
`lunch lineage_scout cp2a user` when `vendor/lineage/vars/aosp_target_release` says
`cp2a`. The helper reads that value automatically.

`tools/build_server/idle/` handles idle shutdown. The keepalive file is
`/var/lib/scout-keepalive`.

## Development phone

Use hot-push tools only with a separate userdebug Scout development install and
Rooted debugging enabled. A user release uses authorized shell ADB. Updates to a
user build go through the signed OTA. If a prior development install has active
adb-remount overlays, remove them via stock ADB overlay teardown on that development
install before starting an OTA and verify the update engine accepts the source.
