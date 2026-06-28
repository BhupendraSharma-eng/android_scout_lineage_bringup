#!/bin/bash
# build_recovery.sh — Build LineageOS recovery image
set -e
export PATH=~/bin:$PATH
cd ~/android/lineage
source build/envsetup.sh
lunch lineage_scout trunk_staging userdebug
mka recoveryimage -j"$(nproc)"
