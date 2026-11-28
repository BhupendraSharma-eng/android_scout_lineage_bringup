#!/bin/bash
#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# Run ON THE WORKBENCH PC. Uploads only what the build server needs from the stock firmware:
#   - device prebuilts (kernel, DTB, DTBO, first-stage modules, dlkm images) + module load lists
#   - every file referenced by proprietary-files.txt (from the extracted partitions)
#   - the firmware images referenced by proprietary-firmware.txt
# then writes ~/scout_build/upload/.complete on the server.
#
# Usage: upload_stock_to_server.sh <device_tree_dir> <extracted_fs_dir> <firmware_dir> [ssh_host]

set -euo pipefail

DT=$(realpath "${1:?device tree dir}")
FS=$(realpath "${2:?extracted partitions dir (vendor/ system_ext/)}")
FW=$(realpath "${3:?firmware dir with *.img}")
HOST=${4:-scout-build}
DEST='scout_build/upload'

list=$(mktemp)
trap 'rm -f "$list"' EXIT
grep -vE '^#|^$' "$DT/proprietary-files.txt" | sed -E 's/^-//; s/[:;|].*//' | sort -u > "$list"

ssh "$HOST" "mkdir -p $DEST/dump $DEST/prebuilts && rm -f $DEST/.complete"

echo "==> prebuilts"
rsync -a --partial --info=stats1 "$DT/prebuilts/" "$HOST:$DEST/prebuilts/"
rsync -a "$DT/modules.load.vendor_ramdisk" "$DT/modules.load.vendor_ramdisk_recovery" "$HOST:$DEST/"

echo "==> blobs ($(wc -l < "$list") files)"
rsync -a --partial --compress --info=progress2,stats1 --files-from="$list" "$FS/" "$HOST:$DEST/dump/"

echo "==> firmware images"
imgs=$(grep -vE '^#|^$' "$DT/proprietary-firmware.txt" | sed -E 's/[;|].*//')
(cd "$FW" && rsync -a --partial --info=stats1 $imgs "$HOST:$DEST/dump/")

ssh "$HOST" "touch $DEST/.complete"
echo "==> upload complete"
