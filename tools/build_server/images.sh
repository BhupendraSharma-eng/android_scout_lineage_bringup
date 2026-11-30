#!/bin/bash
# Build only the flashable images (no target-files / OTA zip): images.sh [targets...]
# Default: every image flash_scout.sh can flash.
sudo touch /var/lib/scout-keepalive
trap "sudo rm -f /var/lib/scout-keepalive" EXIT
cd ~/android/lineage
export USE_CCACHE=1 CCACHE_EXEC=/usr/bin/ccache WITH_ADB_INSECURE=true
source build/envsetup.sh
IMGS=${*:-bootimage initbootimage vendorbootimage systemimage systemextimage productimage vendorimage vbmetaimage vbmetasystemimage}
echo "$(date -u +%FT%TZ) build started (images: $IMGS)" >> ~/scout_build/BUILD_STATUS
if breakfast scout && mka -k $IMGS; then echo "$(date -u +%FT%TZ) BUILD OK" >> ~/scout_build/BUILD_STATUS
else echo "$(date -u +%FT%TZ) BUILD FAILED" >> ~/scout_build/BUILD_STATUS; fi
