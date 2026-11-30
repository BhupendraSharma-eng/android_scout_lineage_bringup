#!/bin/bash
# First build of lineage_scout on scout-build
sudo touch /var/lib/scout-keepalive
trap 'sudo rm -f /var/lib/scout-keepalive' EXIT
cd ~/android/lineage
export USE_CCACHE=1 CCACHE_EXEC=/usr/bin/ccache
# BRING-UP ONLY: debuggable userdebug, adb on at boot without auth (drop for release builds)
export WITH_ADB_INSECURE=true
ccache -M 50G >/dev/null 2>&1 || true
source build/envsetup.sh
echo "$(date -u +%FT%TZ) build started" > ~/scout_build/BUILD_STATUS
if breakfast scout && mka -k bacon; then
  echo "$(date -u +%FT%TZ) BUILD OK" >> ~/scout_build/BUILD_STATUS
else
  echo "$(date -u +%FT%TZ) BUILD FAILED" >> ~/scout_build/BUILD_STATUS
fi
