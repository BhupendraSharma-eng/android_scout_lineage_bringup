#!/usr/bin/env bash
# Safety preflight only. Do not use as an image builder until metadata round-trip is implemented.
set -euo pipefail
: "${STOCK_IMAGE:=$HOME/Projects/android_device_motorola_scout/prebuilts/vendor_dlkm.img}"
: "${OUT:=$PWD/out}"
for tool in fsck.erofs dump.erofs mkfs.erofs; do
    if ! command -v "$tool" >/dev/null; then
        echo "Missing $tool. Fedora package: erofs-utils (ask your administrator to install it)." >&2
        exit 1
    fi
done
mkdir -p "$OUT"
dump.erofs -s "$STOCK_IMAGE"
fsck.erofs "$STOCK_IMAGE"
echo 'Image construction is not implemented: extraction/repacking must preserve and verify all ownership, modes, timestamps and SELinux xattrs. No output image was written.' >&2
exit 1
