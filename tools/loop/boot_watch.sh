#!/usr/bin/env bash
set -u

if (( $# < 1 || $# > 2 )) || [[ ! ${2:-600} =~ ^[1-9][0-9]*$ ]]; then
    echo "Usage: $0 <outdir> [timeout_s=600]" >&2
    exit 2
fi
out=$1
mkdir -p -- "$out/collected" || exit 1
: > "$out/events.txt"
: > "$out/logcat.txt"
: > "$out/dmesg.txt"
event() { printf '%s %s\n' "$(date -u +%FT%TZ)" "$*" >> "$out/events.txt"; }
adb_query() { timeout -k 1 "${ADB_QUERY_TIMEOUT:-5}" adb "$@"; }

workers=()
cleanup() {
    if (( ${#workers[@]} )); then
        kill "${workers[@]}" 2>/dev/null || :
        wait "${workers[@]}" 2>/dev/null || :
        workers=()
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

stream() {
    local kind=$1 child='' fallback=0 result
    trap 'if [[ -n $child ]]; then kill "$child" 2>/dev/null || :; wait "$child" 2>/dev/null || :; fi; exit 0' TERM
    while :; do
        if adb_query wait-for-device >/dev/null 2>&1; then
            if [[ $kind == logcat ]]; then
                adb logcat -b all -v threadtime &
            elif (( ! fallback )); then
                adb shell dmesg -w &
            else
                adb shell cat /proc/kmsg &
            fi
            child=$!
            result=0
            wait "$child" || result=$?
            child=''
            if [[ $kind == dmesg ]]; then
                if (( fallback )); then
                    fallback=0
                elif (( result )) && [[ $(adb_query get-state 2>/dev/null) == device ]]; then
                    fallback=1
                fi
            fi
        fi
        sleep 1
    done
}

collect() {
    local dir=$out/collected path name
    for path in /sys/fs/pstore /data/tombstones /data/anr; do
        name=${path##*/}
        mkdir -p -- "$dir/$name"
        ADB_QUERY_TIMEOUT=20 adb_query pull "$path/." "$dir/$name/" > "$dir/$name.pull.txt" 2>&1 || :
    done
    ADB_QUERY_TIMEOUT=20 adb_query shell dumpsys dropbox --print > "$dir/dropbox.txt" 2>&1 || :
    python3 - "$dir/dropbox.txt" <<'PY'
import pathlib
import re
import sys

path = pathlib.Path(sys.argv[1])
data = path.read_bytes()
entries = list(re.finditer(rb"(?m)^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d(?:\.\d+)?\s", data))
if len(entries) > 50:
    path.write_bytes(data[:entries[0].start()] + data[entries[-50].start():])
PY
    snapshot getprop.txt shell getprop
    snapshot lshal.txt shell lshal
    snapshot services.txt shell service list
    snapshot ps.txt shell ps -A
    snapshot dmesg.txt shell dmesg
    snapshot cmdline.txt shell cat /proc/cmdline
    snapshot getenforce.txt shell getenforce
    snapshot logcat.txt logcat -b all -d -v threadtime
}
snapshot() {
    local name=$1
    shift
    ADB_QUERY_TIMEOUT=15 adb_query "$@" > "$out/collected/$name" 2>&1 || :
}

deadline=$((SECONDS + ${2:-600}))
connected=0 seen=0 reconnects=0 reboots=0 zygote=0 server=0
boot_id=''
reason=timeout
while (( SECONDS < deadline )); do
    remaining=$((deadline - SECONDS))
    (( remaining > 3 )) && remaining=3
    if ! ADB_QUERY_TIMEOUT=$remaining adb_query wait-for-device >/dev/null 2>&1; then
        if (( connected )); then event "adb disconnected"; fi
        connected=0
        if (( SECONDS < deadline )); then sleep 1; fi
        continue
    fi
    props=$(adb_query shell getprop 2>/dev/null) || {
        if (( connected )); then event "adb disconnected"; fi
        connected=0
        sleep 1
        continue
    }
    if (( ! connected )); then
        if (( ! seen )); then
            event "first adb seen"
            seen=1
        else
            (( reconnects += 1 ))
            event "adb reconnected (count=$reconnects)"
            if (( reconnects == 3 )); then event "possible bootloop: repeated adb reconnects"; fi
        fi
        connected=1
        root_result=$(adb_query root 2>&1) || :
        event "adb root: ${root_result//$'\n'/ }"
        if (( ${#workers[@]} == 0 )); then
            stream logcat >> "$out/logcat.txt" 2>&1 & workers+=("$!")
            stream dmesg >> "$out/dmesg.txt" 2>&1 & workers+=("$!")
        fi
        if [[ $root_result == *"restarting adbd"* ]]; then
            event "adbd restart requested by adb root"
            adb_query wait-for-device >/dev/null 2>&1 || :
        fi
    fi

    current_id=$(adb_query shell cat /proc/sys/kernel/random/boot_id 2>/dev/null) || current_id=''
    current_id=${current_id//$'\r'/}
    if [[ $current_id =~ ^[[:xdigit:]-]{36}$ ]]; then
        if [[ -n $boot_id && $current_id != "$boot_id" ]]; then
            (( reboots += 1 ))
            event "kernel reboot detected (count=$reboots)"
            zygote=0 server=0
        fi
        boot_id=$current_id
    fi
    while IFS= read -r prop; do
        case $prop in
            '[sys.boot_completed]:'*|'[init.svc.'*|'[ro.boot.'*) printf '%s\n' "$prop" ;;
        esac
    done <<< "$props" > "$out/properties.txt"
    if (( ! zygote )) && [[ $props == *'[init.svc.zygote]: [running]'* || $props == *'[init.svc.zygote64]: [running]'* ]]; then
        event "zygote started"
        zygote=1
    fi
    if (( ! server )) && adb_query shell pidof system_server >/dev/null 2>&1; then
        event "system_server started"
        server=1
    fi
    if [[ $props == *'[sys.boot_completed]: [1]'* ]]; then
        event "boot_completed"
        reason=boot_completed
        break
    fi
    if (( reboots >= 3 )); then
        reason="3 reboots detected"
        break
    fi
    sleep 1
done
event "collection started ($reason)"
if (( ! connected )); then
    # A disconnected target cannot provide a snapshot. Try one bounded reconnect.
    if adb_query wait-for-device >/dev/null 2>&1; then
        connected=1
        event "adb reconnected for collection"
    fi
fi
if (( connected )); then
    collect
else
    event "collection unavailable: adb offline"
fi
cleanup
event "watch finished ($reason)"
exit 0
