#!/bin/bash
# Tier 2: build an incremental OTA against the build currently on the phone.
# The server keeps every built target-files zip in ~/scout_build/target_files/<build-id>.zip
# (saved by fixbuild.sh). Usage: tools/scout-delta-ota.sh <base-build-id>
#   base-build-id = `adb shell getprop ro.build.version.incremental` on the phone
set -euo pipefail
BASE=${1:?base build id (ro.build.version.incremental on the phone)}
SERVER=${SCOUT_SERVER:-scout-build}
ssh "$SERVER" "cd ~/android/lineage && source build/envsetup.sh >/dev/null && \
  tgt=\$(ls -t out/target/product/scout/obj/PACKAGING/target_files_intermediates/*-target_files*.zip | head -1) && \
  src=~/scout_build/target_files/$BASE.zip && [ -f \"\$src\" ] && \
  ota_from_target_files -k vendor/lineage-priv/keys/releasekey -i \"\$src\" \"\$tgt\" ~/scout_build/delta-from-$BASE.zip && \
  ls -la ~/scout_build/delta-from-$BASE.zip"
scp "$SERVER:scout_build/delta-from-$BASE.zip" .
echo "sideload with: adb reboot sideload-auto-reboot && adb wait-for-sideload && adb sideload delta-from-$BASE.zip"
