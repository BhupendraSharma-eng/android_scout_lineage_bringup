#!/system/bin/sh
# usage: swap.sh <module.ko>   reload the MTK wlan driver and bring Wi-Fi back
KO=${1:-/data/local/tmp/wlan_test.ko}
L=/data/local/tmp/swap.log; exec > $L 2>&1
echo "start $(date) ko=$KO"; sync
svc wifi disable; svc bluetooth disable; sleep 8   # pre-cal only re-runs with BT and Wi-Fi both off
rmmod wlan_drv_gen4m_6878; echo "rmmod rc=$?"
if insmod $KO; then echo "insmod OK"; else echo "insmod FAILED rc=$?"; insmod /vendor_dlkm/lib/modules/wlan_drv_gen4m_6878.ko; echo "stock reload rc=$?"; fi
sleep 1; setprop ctl.restart wlan_assistant; sleep 4      # replays NVRAM -> registers chrdev/conninfra callbacks
input keyevent KEYCODE_SLEEP; sleep 3; input keyevent KEYCODE_WAKEUP; sleep 8   # conninfra re-runs pre-cal on screen-on
svc wifi enable; sleep 12; svc bluetooth enable
cmd wifi status | head -1; ip -4 addr show wlan0 | grep inet
echo "done $(date)"
