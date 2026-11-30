#!/bin/bash
# Incremental GApps release build (same settings as release.sh, no installclean)
sudo touch /var/lib/scout-keepalive
cd ~/android/lineage
export BUILD_USERNAME=bhupendra BUILD_HOSTNAME=scout-build
export USE_CCACHE=1 CCACHE_EXEC=/usr/bin/ccache SCOUT_GAPPS=true
unset WITH_ADB_INSECURE
source build/envsetup.sh
OUT=out/target/product/scout
echo "$(date -u +%FT%TZ) fixbuild started" >> ~/scout_build/BUILD_STATUS
breakfast scout && rm -f $OUT/lineage-*.zip && mka bacon && echo "$(date -u +%FT%TZ) fixbuild OK $(ls $OUT/lineage-*-scout.zip)" >> ~/scout_build/BUILD_STATUS || echo "$(date -u +%FT%TZ) fixbuild FAILED" >> ~/scout_build/BUILD_STATUS
