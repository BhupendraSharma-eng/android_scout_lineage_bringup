#!/bin/bash
set -e
export PATH=~/bin:$PATH

# Kill repo sync if running
for pid in $(ps aux | awk '/repo sync -c/ && !/awk/ {print $2}'); do
    kill "$pid" 2>/dev/null || true
done
sleep 2

# Backup device/vendor
mkdir -p ~/scout_build/rom_backup
rm -rf ~/scout_build/rom_backup/device_motorola_scout ~/scout_build/rom_backup/vendor_motorola_scout
cp -r ~/android/lineage/device/motorola/scout ~/scout_build/rom_backup/device_motorola_scout
cp -r ~/android/lineage/vendor/motorola/scout ~/scout_build/rom_backup/vendor_motorola_scout
echo "Backup: $(find ~/scout_build/rom_backup/device_motorola_scout/prebuilts/modules -name '*.ko' | wc -l) kernel modules"

# Re-init LineageOS 23.2
rm -rf ~/android/lineage
mkdir -p ~/android/lineage
cd ~/android/lineage
repo init -u https://github.com/LineageOS/android.git -b lineage-23.2 --depth=1 --git-lfs --quiet

mkdir -p .repo/local_manifests
cp ~/scout_build/local_files/scout.xml .repo/local_manifests/

mkdir -p device/motorola vendor/motorola
cp -r ~/scout_build/rom_backup/device_motorola_scout device/motorola/scout
cp -r ~/scout_build/rom_backup/vendor_motorola_scout vendor/motorola/scout

echo "=== LineageOS branch ==="
repo info -o | head -3

# Start 23.2 sync in background
nohup repo sync -c -j8 --force-sync --no-clone-bundle --no-tags > ~/scout_build/lineage_sync.log 2>&1 &
echo "SYNC_STARTED pid=$!"
echo "MIGRATION_TO_23.2_COMPLETE"
