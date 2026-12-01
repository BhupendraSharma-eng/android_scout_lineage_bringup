#!/bin/bash
# Iterate Soong analysis, dropping blob libs that Soong rejects with "partition is different".
sudo touch /var/lib/scout-keepalive
trap 'sudo rm -f /var/lib/scout-keepalive' EXIT
cd ~/android/lineage
unset WITH_ADB_INSECURE
source build/envsetup.sh >/dev/null && breakfast scout user >/dev/null 2>&1 || exit 1
DROP=~/scout_build/dropped.txt; touch $DROP
for i in $(seq 1 15); do
  m nothing > ~/scout_build/soong_iter.log 2>&1 && { echo "iter $i: soong analysis OK"; break; }
  names=$(grep -oE 'partition is different: [a-z_]+\([^)]+\) != vendor\(prebuilt_[^)]+\)' ~/scout_build/soong_iter.log | sed -E 's/.*prebuilt_([^)]+)\)/\1/' | sort -u)
  if [ -z "$names" ]; then echo "iter $i: other error"; grep -E "^error:|error:" ~/scout_build/soong_iter.log | head -20; break; fi
  echo "iter $i: dropping $(echo $names | tr '\n' ' ')"
  for n in $names; do
    echo $n >> $DROP
    # remove the vendor/lib64/<n>.so line (and its SYMLINK/MODULE_SUFFIX variants)
    sed -i -E "\#^-?vendor/(lib64|bin)/([^;:|]*/)?${n//./\\.}(\.so)?([;:|].*)?\$#d" device/motorola/scout/proprietary-files.txt
  done
  (cd device/motorola/scout && ./setup-makefiles.py > ~/scout_build/setup.log 2>&1)
done
echo "dropped total: $(wc -l < $DROP)"
