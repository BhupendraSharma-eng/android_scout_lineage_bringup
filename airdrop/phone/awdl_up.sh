#!/system/bin/sh
# Bring up AWDL on scout (needs the patched wlan driver loaded).
# usage: awdl_up.sh [awdl-mac] [channel 6|44|149]
A=${1:-2a:11:22:33:44:55}; CH=${2:-36}; D=/data/local/tmp
pkill -x owl 2>/dev/null
# p2p0 carries the AWDL address: its P2P device BSS becomes the firmware own-MAC
ip link set p2p0 down; ip link set p2p0 address $A; ip link set p2p0 up
$D/awdl_probe ctl wlan0 0 >/dev/null; sleep 1            # creates awdlmon0
ip link set awdlmon0 down 2>/dev/null; ip link set awdlmon0 address $A; ip link set awdlmon0 up
OWL_PEER_TIMEOUT_MS=${OWL_PEER_TIMEOUT_MS:-10000} nohup $D/owl -i awdlmon0 -c $CH -N -v > $D/owl.log 2>&1 &   # owl keeps the BSS on $CH
sleep 3
# Android policy routing knows nothing about awdl0: give it a table
ip -6 route add fe80::/64 dev awdl0 table 97 2>/dev/null
ip -6 rule add oif awdl0 lookup 97 prio 999 2>/dev/null
ip -6 rule add iif awdl0 lookup 97 prio 998 2>/dev/null
ip -br link show awdl0; ip -6 addr show awdl0 | grep inet6
