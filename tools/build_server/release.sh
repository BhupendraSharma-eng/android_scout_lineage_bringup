#!/bin/bash
# Release build: vanilla + GApps OTA zips (no WITH_ADB_INSECURE). Outputs in ~/release/<variant>/
sudo touch /var/lib/scout-keepalive
trap "sudo rm -f /var/lib/scout-keepalive" EXIT
cd ~/android/lineage
export BUILD_USERNAME=bhupendra BUILD_HOSTNAME=scout-build
export USE_CCACHE=1 CCACHE_EXEC=/usr/bin/ccache
unset WITH_ADB_INSECURE
source build/envsetup.sh
OUT=out/target/product/scout
for v in vanilla gapps; do
  if [ $v = gapps ]; then export SCOUT_GAPPS=true; else unset SCOUT_GAPPS; fi
  echo "$(date -u +%FT%TZ) release $v started" >> ~/scout_build/BUILD_STATUS
  breakfast scout && m installclean && rm -f $OUT/lineage-*.zip && mka bacon || { echo "$(date -u +%FT%TZ) release $v FAILED" >> ~/scout_build/BUILD_STATUS; exit 1; }
  d=~/release/$v; rm -rf $d; mkdir -p $d
  z=$(ls -t $OUT/lineage-*-scout.zip | head -1)
  cp $z $d/$(basename $z .zip)-$v.zip
  for i in boot init_boot vendor_boot dtbo vbmeta; do cp $OUT/$i.img $d/; done
  (cd $d && sha256sum * > SHA256SUMS)
  echo "$(date -u +%FT%TZ) release $v OK $(basename $z)" >> ~/scout_build/BUILD_STATUS
done
echo "$(date -u +%FT%TZ) RELEASE DONE" >> ~/scout_build/BUILD_STATUS
