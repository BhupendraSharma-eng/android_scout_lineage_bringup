#!/bin/bash
# One-time setup for tools/scout-hotpush.sh on a userdebug build with an unlocked
# bootloader: disables dm-verity so adb remount can put a writable overlayfs over
# system/system_ext/product/vendor. User data is kept. A full OTA (or
# `adb enable-verity` + reboot) restores the original read-only partitions.
set -euo pipefail
adbs() { adb ${ANDROID_SERIAL:+-s "$ANDROID_SERIAL"} "$@"; }
if [[ "$(adbs shell getprop ro.build.type | tr -d '\r')" != userdebug ]]; then
    echo "Hot-push requires a userdebug Scout development build" >&2
    exit 1
fi
adbs root >/dev/null; adbs wait-for-device
adbs disable-verity
adbs reboot; adbs wait-for-device
until [ "$(adbs shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do sleep 5; done
adbs root >/dev/null; adbs wait-for-device
adbs remount
adbs reboot; adbs wait-for-device
until [ "$(adbs shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do sleep 5; done
adbs root >/dev/null; adbs wait-for-device
adbs remount && echo "hot-push ready"
