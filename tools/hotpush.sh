#!/bin/bash
#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# Fast bring-up loop: push individual changed files from the build server's out/ dir to a
# running userdebug scout over an adb overlayfs remount, then reboot. No image build/flash.
#
#   hotpush.sh [--build "<m targets>"] [--no-reboot] <device path>...
#     e.g. hotpush.sh vendor/etc/init/init.foo.rc vendor/lib64/libbar.so
#          hotpush.sh --build "android.hardware.foo-service" vendor/bin/hw/android.hardware.foo-service
#
# Needs: adb root allowed (Developer options -> Rooted debugging), hashtree disabled in vbmeta
# (bring-up builds have flags=1). The first remount reboots once to set up overlayfs.
# Files pushed this way live in the overlay until the partition is flashed again.

set -euo pipefail
HOST=${SCOUT_HOST:-scout-build}
OUT='android/lineage/out/target/product/scout'
STAGE=${STAGE:-$HOME/Projects/scout_dump/hotpush}
BUILD=""; REBOOT=1; FILES=()
while [ $# -gt 0 ]; do
    case $1 in
        --build) BUILD=$2; shift 2 ;;
        --no-reboot) REBOOT=0; shift ;;
        *) FILES+=("$1"); shift ;;
    esac
done
[ ${#FILES[@]} -gt 0 ] || { echo "usage: $0 [--build targets] <device path>..." >&2; exit 1; }

if [[ "$(adb shell getprop ro.build.type | tr -d '\r')" != userdebug ]]; then
    echo "Hot-push requires a userdebug Scout development build" >&2
    exit 1
fi

if [ -n "$BUILD" ]; then
    echo "==> m $BUILD (on $HOST)"
    ssh "$HOST" "cd ~/android/lineage && source build/envsetup.sh >/dev/null && breakfast scout userdebug >/dev/null && m $BUILD" \
        > "$STAGE.build.log" 2>&1 || { tail -30 "$STAGE.build.log"; exit 1; }
fi

mkdir -p "$STAGE"
for f in "${FILES[@]}"; do
    f=${f#/}
    mkdir -p "$STAGE/$(dirname "$f")"
    rsync -a "$HOST:$OUT/$f" "$STAGE/$f"
done

adb root >/dev/null
adb wait-for-device
if ! adb shell 'mount | grep -q "^overlay on /vendor "'; then
    echo "==> adb remount (first time: sets up overlayfs, reboots)"
    out=$(adb remount 2>&1 || true); echo "$out"
    if echo "$out" | grep -qi reboot; then
        adb reboot; adb wait-for-device; adb root >/dev/null; adb wait-for-device; adb remount
    fi
fi

for f in "${FILES[@]}"; do
    f=${f#/}
    echo "==> push /$f"
    adb push "$STAGE/$f" "/$f" >/dev/null
done
adb shell 'restorecon -R /vendor/etc/init /vendor/lib64 /vendor/bin /system_ext 2>/dev/null; sync'
[ $REBOOT = 1 ] && { echo "==> reboot"; adb reboot; }
echo "done"
