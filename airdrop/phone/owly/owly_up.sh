#!/system/bin/sh
# Start Owly on scout. Needs the AWDL driver loaded (swap.sh) and wlan0
# connected to an AP on channel 44 (or 149/6).
# usage: owly_up.sh [awdl-mac]   then: owly receive / owly send (see README)
A=${1:-2a:11:22:33:44:55}; D=/data/local/tmp; O=/data/adb/owly
T=/data/data/com.termux/files/usr
mkdir -p $O/run
[ -f $O/route.pid ] && kill $(cat $O/route.pid) 2>/dev/null
FREQ=$($D/iw dev wlan0 link | sed -n 's/.*freq: \([0-9]*\).*/\1/p')
if [ -n "$FREQ" ]; then
  # Wi-Fi connected: AWDL on its channel. p2p0 carries the AWDL address:
  # its P2P device BSS is the firmware own-MAC that ACKs.
  ip link set p2p0 down; ip link set p2p0 address $A; ip link set p2p0 up
  # creates awdlmon0 and keeps the P2P device BSS on the AP's channel
  $D/awdl_probe ctl wlan0 $FREQ 1; sleep 1
else
  # No Wi-Fi: the station BSS drops everything, so a P2P GO on p2p0 holds
  # the channel on the AWDL address, and AWDL frames go out on its BSS
  # (awdl_ctl flags 50 = 2 data on its BSS + 16 a STA_REC per peer + 32
  # multicast also as unicast to each peer).
  FREQ=${AWDL_FREQ:-5745}
  $D/iw dev p2p0 ap stop 2>/dev/null
  ip link set p2p0 down; ip link set p2p0 address $A
  $D/iw dev p2p0 set type __p2pgo; ip link set p2p0 up
  M=$(echo $A | tr -d :)
  # beacon: SSID DIRECT-aw, OFDM rates; nobody is meant to join it
  $D/iw dev p2p0 ap start DIRECT-aw $FREQ 20 100 2 head \
    80000000ffffffffffff${M}${M}00000000000000000000640001000009444952454354\
2d617701088c129824b048606c || { echo "can't start the P2P GO on $FREQ"; exit 1; }
  $D/awdl_probe ctl p2p0 $FREQ ${AWDL_GO_FLAGS:-50}; sleep 1
fi
ip link set awdlmon0 down; ip link set awdlmon0 address $A; ip link set awdlmon0 up
# a private D-Bus system bus, and owlyd on it
pkill -f "$O/bus.conf"; pkill -x owlyd; rm -f $O/bus
LD_LIBRARY_PATH=$T/lib $T/bin/dbus-daemon --config-file=$O/bus.conf --fork --nopidfile </dev/null >/dev/null 2>&1
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=$O/bus
RUST_LOG=${RUST_LOG:-info} nohup $D/owlyd --bus $DBUS_SYSTEM_BUS_ADDRESS </dev/null > $O/owlyd.log 2>&1 &
# Android policy routing knows nothing about awdl0: give it a table once it exists
( for i in $(seq 120); do
    if ip link show awdl0 >/dev/null 2>&1; then
      ip -6 route replace fe80::/64 dev awdl0 table 97
      ip -6 rule add oif awdl0 lookup 97 prio 999 2>/dev/null
      ip -6 rule add iif awdl0 lookup 97 prio 998 2>/dev/null
      sleep 5
    else sleep 1; fi
  done ) >/dev/null 2>&1 &
echo $! > $O/route.pid
echo "AWDL on $FREQ MHz as $A; owlyd log: $O/owlyd.log"
echo "export DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SYSTEM_BUS_ADDRESS"
