#!/bin/bash
cd ~/android/lineage && unset WITH_ADB_INSECURE &&
  source build/envsetup.sh >/dev/null && breakfast scout user >/dev/null || exit 1
echo "$(date -u +%FT%TZ) vintf check" >> ~/scout_build/BUILD_STATUS
if m check-vintf-all > ~/scout_build/vintf.log 2>&1; then
  echo "$(date -u +%FT%TZ) VINTF OK" >> ~/scout_build/BUILD_STATUS
  exec bash ~/scout_build/build.sh > ~/scout_build/build.log 2>&1
else
  echo "$(date -u +%FT%TZ) VINTF FAILED" >> ~/scout_build/BUILD_STATUS
fi
