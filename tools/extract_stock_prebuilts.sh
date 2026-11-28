#!/bin/bash
#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# Populate device/motorola/scout/prebuilts/ from a stock Motorola fastboot zip.
# Usage: extract_stock_prebuilts.sh <stock-fastboot.zip> <device_tree_dir> [workdir]
#
# Produces (all taken unchanged from stock A171VCH.41-15):
#   prebuilts/kernel                      GKI Image.gz          (boot.img)
#   prebuilts/dtb/mt6878.dtb              DTB                   (vendor_boot.img)
#   prebuilts/dtbo.img                    DTBO                  (dtbo.img)
#   prebuilts/modules/vendor_ramdisk/*.ko first-stage modules   (vendor_boot ramdisk)
#   prebuilts/vendor_dlkm.img             vendor_dlkm           (super)
#   prebuilts/system_dlkm.img             system_dlkm           (super)
#   modules.load.vendor_ramdisk{,_recovery}
#
# Requires: unzip md5sum simg2img lpunpack unpack_bootimg lz4 cpio

set -euo pipefail

ZIP=$(realpath "${1:?stock fastboot zip}")
DT=$(realpath "${2:?device tree dir}")
WORK=${3:-$(mktemp -d)}
mkdir -p "$WORK"
cd "$WORK"

for t in unzip md5sum simg2img lpunpack unpack_bootimg lz4 cpio; do
    command -v "$t" >/dev/null || { echo "missing tool: $t" >&2; exit 1; }
done

echo "==> Unpacking $ZIP"
mkdir -p fw && unzip -q -o "$ZIP" -d fw

echo "==> Verifying MD5s from flashfile.xml"
grep -o 'MD5="[0-9a-f]*" filename="[^"]*"' fw/flashfile.xml \
    | sed -E 's/MD5="([0-9a-f]+)" filename="([^"]+)"/\1  \2/' | sort -u -k2 > md5.txt
(cd fw && md5sum --quiet -c ../md5.txt)

echo "==> boot / vendor_boot"
rm -rf boot vendor_boot vr0
unpack_bootimg --boot_img fw/boot.img --out boot >/dev/null
unpack_bootimg --boot_img fw/vendor_boot.img --out vendor_boot >/dev/null
mkdir vr0 && (cd vr0 && lz4 -dc ../vendor_boot/vendor_ramdisk00 | cpio -idm 2>/dev/null)

echo "==> super (sparse chunks in flash order)"
mapfile -t CHUNKS < <(grep -o 'super.img_sparsechunk\.[0-9]*' fw/flashfile.xml | sed 's|^|fw/|')
simg2img "${CHUNKS[@]}" super.raw
mkdir -p super && lpunpack -p vendor_dlkm_a -p system_dlkm_a super.raw super/ >/dev/null

echo "==> Installing into $DT/prebuilts"
P="$DT/prebuilts"
rm -rf "$P/modules/vendor_ramdisk" && mkdir -p "$P/dtb" "$P/modules/vendor_ramdisk"
cp boot/kernel "$P/kernel"
cp vendor_boot/dtb "$P/dtb/mt6878.dtb"
cp fw/dtbo.img "$P/dtbo.img"
cp super/vendor_dlkm_a.img "$P/vendor_dlkm.img"
cp super/system_dlkm_a.img "$P/system_dlkm.img"
cp vr0/lib/modules/*.ko "$P/modules/vendor_ramdisk/"
cp vr0/lib/modules/modules.load "$DT/modules.load.vendor_ramdisk"
cp vr0/lib/modules/modules.load.recovery "$DT/modules.load.vendor_ramdisk_recovery"

# Every module named in the load lists must be present
missing=0
while read -r m; do
    [ -f "$P/modules/vendor_ramdisk/$(basename "$m")" ] || { echo "missing module $m" >&2; missing=1; }
done < <(cat "$DT/modules.load.vendor_ramdisk" "$DT/modules.load.vendor_ramdisk_recovery")
[ "$missing" = 0 ]

echo "==> Done: $(ls "$P/modules/vendor_ramdisk" | wc -l) first-stage modules, $(du -sh "$P" | cut -f1) total"
echo "    (workdir $WORK can be deleted)"
