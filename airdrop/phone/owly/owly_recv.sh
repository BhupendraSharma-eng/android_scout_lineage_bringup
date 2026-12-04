#!/system/bin/sh
# owly_recv.sh [name]: hold the radio and receive into /sdcard/Download/AirDrop
export HOME=/data/adb/owly DBUS_SYSTEM_BUS_ADDRESS=unix:path=/data/adb/owly/bus RUST_LOG=${RUST_LOG:-info}
O=/data/adb/owly; D=/data/local/tmp
pkill -f "owly receive"
mkdir -p /sdcard/Download/AirDrop
pgrep -f "owly radio up" >/dev/null || setsid $D/owly radio up </dev/null >$O/radio.log 2>&1 &
for i in $(seq 20); do ip link show awdl0 >/dev/null 2>&1 && break; sleep 1; done
sleep 2
setsid $D/owly receive --name "${1:-Scout}" --dir /sdcard/Download/AirDrop --accept </dev/null >$O/recv.log 2>&1 &
sleep 3; cat $O/radio.log $O/recv.log
