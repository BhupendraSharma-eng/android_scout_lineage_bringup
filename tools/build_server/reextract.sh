#!/bin/bash
sudo touch /var/lib/scout-keepalive
cd ~/android/lineage
rm -rf ~/scout_build/dump-work && cp -a ~/scout_build/upload/dump ~/scout_build/dump-work
rm -rf vendor/motorola/scout/proprietary
(cd device/motorola/scout && ./extract-files.py ~/scout_build/dump-work) > ~/scout_build/extract.log 2>&1 && echo "extract OK: $(find vendor/motorola/scout/proprietary -type f | wc -l) files" || { echo "extract FAILED"; tail -20 ~/scout_build/extract.log; exit 1; }
if grep -q "file not found" ~/scout_build/extract.log || [ ! -f vendor/motorola/scout/scout-vendor.mk ]; then
  echo "extract INCOMPLETE:"; grep "file not found" ~/scout_build/extract.log | head; exit 1
fi
rm -rf ~/scout_build/dump-work
for f in vendor/lib64/libtpa.so vendor/lib64/hw/audio.primary.mediatek.so; do readelf -dW vendor/motorola/scout/proprietary/$f | grep -E "keymint|bluetooth.audio" | sed "s|^|  $f |"; done; grep -c "mediatek-stock" vendor/motorola/scout/proprietary/vendor/etc/init/thermal-mediatek.rc | sed "s/^/  thermal rc patched: /"
rm -f ~/scout_build/unify.json; exec python3 ~/scout_build/unify.py
