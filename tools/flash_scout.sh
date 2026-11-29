#!/bin/bash
#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# Flash a LineageOS build to slot _a of scout. (Stock on _b was the fallback until its logical
# partitions were deleted on 2026-11-29; physical _b partitions are still stock.)
#
#   flash_scout.sh first  <image_dir> <stock_fw_dir> [--go]   full install to slot a
#   flash_scout.sh update <image_dir> <img>...       [--go]   re-flash only the given images to slot a
#   flash_scout.sh rollback                          [--go]   set slot b (stock) active + wipe data
#
# Without --go every command is only printed (dry run).
# Never touches: preloader, efuse, gpt, nvdata/nvram/protect*/persist, seccfg, frp, any _b partition.

set -euo pipefail
MODE=${1:?mode}; shift
GO=0; ARGS=()
for a in "$@"; do [ "$a" = --go ] && GO=1 || ARGS+=("$a"); done
LOG=${LOG:-$HOME/Projects/scout_dump/flash_logs/$(date +%Y%m%d-%H%M%S)-$MODE.log}
mkdir -p "$(dirname "$LOG")"

say() { echo "==> $*" | tee -a "$LOG"; }
die() { echo "!!! $*" | tee -a "$LOG" >&2; exit 1; }
run() {
    echo "+ $*" | tee -a "$LOG"
    if [ $GO = 1 ]; then "$@" 2>&1 | tee -a "$LOG"; return "${PIPESTATUS[0]}"; fi
}

# Physical images flashed from the bootloader, logical ones from fastbootd
PHYS=(boot init_boot vendor_boot dtbo vbmeta vbmeta_system)
LOGICAL=(system system_ext product vendor vendor_dlkm system_dlkm)
# Stock A/B firmware (same A171VCH.41-15 as slot b) written to slot a so both slots match
FIRMWARE=(apusys ccu connsys_bt connsys_gnss connsys_wifi dpm gpueb gz lk mcf_ota mcupm modem pi_img scp spmfw sspm tee vcp)
ALLOWED=" ${PHYS[*]} ${LOGICAL[*]} ${FIRMWARE[*]} "

fb() { fastboot "$@" 2>&1; }
getvar() { fb getvar "$1" | sed -nE "s/^(\(bootloader\) )?$1: ?//p" | head -1; }

wait_fastboot() {  # $1 = yes (fastbootd) / no (bootloader)
    [ $GO = 1 ] || { echo "+ (wait for fastboot, userspace=$1)" | tee -a "$LOG"; return; }
    for _ in $(seq 1 90); do
        if fastboot devices | grep -q .; then
            [ "$(getvar is-userspace)" = "$1" ] && return 0
        fi
        sleep 2
    done
    die "device not in fastboot (userspace=$1) after 180 s"
}

check_device() {
    [ $GO = 1 ] || { say "dry run: device checks skipped"; return; }
    [ "$(fastboot devices | wc -l)" = 1 ] || die "need exactly one fastboot device"
    [ "$(getvar product)" = scout ] || die "product is not scout"
    local unlocked; unlocked=$(getvar unlocked)
    [ "$unlocked" = yes ] || [ "$(getvar securestate)" = flashing_unlocked ] || die "bootloader is not unlocked"
}

verify_fw_md5() {  # stock firmware images must match servicefile.xml MD5s
    local fw=$1 n md5 want
    for n in "${FIRMWARE[@]}"; do
        want=$(grep -oE "MD5=\"[0-9a-f]+\" filename=\"$n.img\"" "$fw/servicefile.xml" | grep -oE '[0-9a-f]{32}') \
            || die "$n.img not in servicefile.xml"
        md5=$(md5sum "$fw/$n.img" | cut -d' ' -f1)
        [ "$md5" = "$want" ] || die "$n.img MD5 mismatch"
    done
    say "stock firmware MD5s verified (${#FIRMWARE[@]} images)"
}

to_bootloader() {
    if adb devices 2>/dev/null | grep -qwE "device|recovery"; then run adb reboot bootloader
    elif [ $GO = 1 ] && [ "$(getvar is-userspace)" = yes ]; then run fastboot reboot bootloader; fi
    wait_fastboot no
}

case $MODE in
first)
    IMG=${ARGS[0]:?image_dir}; FW=${ARGS[1]:?stock_fw_dir}
    python3 "$(dirname "$0")/preflash_check.py" "$IMG" "$FW" | tee -a "$LOG"
    [ "${PIPESTATUS[0]}" = 0 ] || die "preflash_check failed"
    verify_fw_md5 "$FW"
    to_bootloader; check_device
    [ $GO = 0 ] || [ "$(getvar current-slot)" = b ] || die "expected stock on active slot b"

    say "phase 1: stock fastbootd (slot b) -> logical partitions for slot a"
    run fastboot reboot fastboot; wait_fastboot yes
    # stale COW partitions from the last stock OTA (snapshot-update-status: none) take 2.1 GB
    run fastboot snapshot-update cancel
    # cancel does not remove the *-cow partitions when the status is already "none"
    if [ $GO = 1 ]; then
        for c in $(fb getvar all | sed -nE 's/^\(bootloader\) is-logical:([a-z_]+_b-cow):yes.*/\1/p' | sort -u); do
            run fastboot delete-logical-partition "$c"
        done
    else
        echo "+ fastboot delete-logical-partition <each *_b-cow>" | tee -a "$LOG"
    fi
    for n in "${LOGICAL[@]}"; do
        # slot a has no logical partitions yet; fastboot resizes them to the image when flashing
        if [ $GO = 0 ] || [ "$(getvar "is-logical:${n}_a")" != yes ]; then
            run fastboot create-logical-partition "${n}_a" 0
        fi
        run fastboot flash "${n}_a" "$IMG/$n.img"
    done

    say "phase 2: bootloader -> physical images + stock firmware for slot a"
    run fastboot reboot bootloader; wait_fastboot no
    for n in "${FIRMWARE[@]}"; do run fastboot flash "${n}_a" "$FW/$n.img"; done
    # lk "Preflash validation" checks boot/init_boot/vendor_boot against the hash descriptor in
    # the ACTIVE slot's vbmeta (image_size must fit the upload). Flash our vbmeta first and make
    # slot a active, so the images are checked against their own descriptors (not stock's).
    run fastboot flash vbmeta_a "$IMG/vbmeta.img"
    run fastboot flash vbmeta_system_a "$IMG/vbmeta_system.img"
    run fastboot --set-active=a
    for n in "${PHYS[@]}"; do
        case $n in vbmeta|vbmeta_system) continue ;; esac
        run fastboot flash "${n}_a" "$IMG/$n.img"
    done

    say "phase 3: activate slot a, wipe data (stock /data cannot be reused), boot"
    run fastboot --set-active=a
    run fastboot -w
    run fastboot reboot
    say "done. Next: tools/iterate.sh <iter-name>   (rollback: $0 rollback --go)"
    ;;
update)
    IMG=${ARGS[0]:?image_dir}; LIST=("${ARGS[@]:1}")
    [ ${#LIST[@]} -gt 0 ] || die "name the images to flash"
    for n in "${LIST[@]}"; do
        case "$ALLOWED" in *" $n "*) ;; *) die "$n is not an allowed partition" ;; esac
        [ -f "$IMG/$n.img" ] || die "$IMG/$n.img missing"
    done
    need_fbd=0; for n in "${LIST[@]}"; do case " ${LOGICAL[*]} " in *" $n "*) need_fbd=1 ;; esac; done
    # files hot-pushed with hotpush.sh live in an overlayfs upper dir that would shadow the new
    # images; "adb enable-verity" tears the overlays down (our vbmeta disables verity again)
    if [ $GO = 1 ] && adb devices 2>/dev/null | grep -qw device && adb shell 'mount | grep -q "^overlay on /vendor "'; then
        run adb root; adb wait-for-device; run adb enable-verity
    fi
    to_bootloader; check_device
    [ $GO = 0 ] || [ "$(getvar current-slot)" = a ] || die "update mode expects Lineage active on slot a"
    # vbmeta first: lk preflash-validates boot images against the active slot's vbmeta
    ORDER=()
    for n in vbmeta vbmeta_system; do case " ${LIST[*]} " in *" $n "*) ORDER+=("$n") ;; esac; done
    for n in "${LIST[@]}"; do case $n in vbmeta|vbmeta_system) ;; *) ORDER+=("$n") ;; esac; done
    for n in "${ORDER[@]}"; do
        case " ${LOGICAL[*]} " in *" $n "*) continue ;; esac
        run fastboot flash "${n}_a" "$IMG/$n.img"
    done
    if [ $need_fbd = 1 ]; then
        run fastboot reboot fastboot; wait_fastboot yes
        for n in "${LIST[@]}"; do
            case " ${LOGICAL[*]} " in *" $n "*) run fastboot flash "${n}_a" "$IMG/$n.img" ;; esac
        done
    fi
    # WIPE=1: clean install (signing keys / GApps changes need a fresh /data)
    if [ "${WIPE:-0}" = 1 ]; then say "wiping userdata and metadata"; run fastboot -w; fi
    run fastboot reboot
    ;;
rollback)
    # The stock logical partitions on slot b were deleted on 2026-11-29 to make room in super
    # (Moto Camera). Slot b has no system any more: restore stock with the full firmware package.
    if [ $GO = 1 ] && [ "${FORCE_ROLLBACK:-0}" != 1 ]; then
        die "slot b has no stock system; flash the stock firmware package instead (FORCE_ROLLBACK=1 to override)"
    fi
    to_bootloader; check_device
    run fastboot --set-active=b
    run fastboot -w
    run fastboot reboot
    ;;
*) die "unknown mode $MODE" ;;
esac
say "log: $LOG"
