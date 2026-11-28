#!/bin/bash
#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# Pull the flashable images of the latest scout build from the build server (rsync delta:
# unchanged images are skipped, changed ones transfer only the differing blocks).
#
# Usage: pull_images.sh [dest_dir] [ssh_host]
#   dest_dir defaults to ~/Projects/scout_dump/out_scout

set -euo pipefail
DEST=${1:-$HOME/Projects/scout_dump/out_scout}
HOST=${2:-scout-build}
OUT='android/lineage/out/target/product/scout'
IMGS='boot init_boot vendor_boot dtbo vbmeta vbmeta_system system system_ext product vendor vendor_dlkm system_dlkm'

mkdir -p "$DEST/system"
files=(); for i in $IMGS; do files+=("$OUT/$i.img"); done
before=$(cd "$DEST" && md5sum ./*.img 2>/dev/null || true)
rsync -a --partial --inplace --no-whole-file --info=progress2,stats1 \
    $(printf "$HOST:%s " "${files[@]}") "$DEST/"
rsync -a "$HOST:$OUT/system/build.prop" "$DEST/system/build.prop"
after=$(cd "$DEST" && md5sum ./*.img)
echo "==> changed images:"
diff <(echo "$before") <(echo "$after") | sed -nE 's#^> [0-9a-f]+  \./(.*)\.img$#    \1#p' || true
echo "==> next: tools/preflash_check.py $DEST ~/Projects/scout_dump/firmware --stock-super-dir ~/Projects/scout_dump/unpacked/super"
