#!/system/bin/sh
# owly_ctl.sh: what the Scout Drop app runs as root.
#   start                 bring AWDL up (idempotent) and hold the radio
#   stop                  release the radio and stop owlyd
#   status                prints driver/radio/awdl0 state, one word each
#   receive NAME          JSON lines; reads accept/decline on stdin
#   browse [SECONDS]      JSON lines
#   send TARGET FILE...   JSON lines; TARGET is an AWDL MAC or a name/instance
#   sendurl TARGET URL
#   cancel                stops a send or browse
export HOME=/data/adb/owly DBUS_SYSTEM_BUS_ADDRESS=unix:path=/data/adb/owly/bus RUST_LOG=${RUST_LOG:-warn}
O=/data/adb/owly; D=/data/local/tmp; IN=/sdcard/Download/AirDrop

die() { echo "$*" >&2; exit 1; }

case "$1" in
start)
  # Wi-Fi connected: AWDL shares its channel. Not connected: alone on 149
  # (radio.toml's standalone_freq).
  ip link show wlan0 >/dev/null 2>&1 || die "Wi-Fi is off: turn it on (it can stay disconnected)"
  if ! pgrep -x owlyd >/dev/null || [ ! -S $O/bus ]; then
    sh $D/owly_up.sh >$O/up.log 2>&1 || die "$(cat $O/up.log)"
    [ -d /sys/class/net/awdlmon0 ] || die "the AWDL Wi-Fi driver isn't loaded"
    sleep 1
  fi
  if ! pgrep -f "owly radio up" >/dev/null; then
    setsid $D/owly radio up </dev/null >$O/radio.log 2>&1 &
  fi
  for i in $(seq 20); do
    ip link show awdl0 >/dev/null 2>&1 && ip -6 addr show dev awdl0 | grep -q fe80 && break
    sleep 1
  done
  ip link show awdl0 >/dev/null 2>&1 || die "AWDL didn't come up: $(tail -3 $O/radio.log)"
  mkdir -p $IN
  echo up
  ;;
stop)
  pkill -f "owly receive"; pkill -f "owly radio up"; [ -f $O/route.pid ] && kill $(cat $O/route.pid) 2>/dev/null; rm -f $O/route.pid; sleep 1
  pkill -x owlyd; pkill -f "$O/bus.conf"; rm -f $O/bus
  # end the remain-on-channel keeper: Wi-Fi gets its radio back
  FREQ=$($D/iw dev wlan0 link | sed -n 's/.*freq: \([0-9]*\).*/\1/p')
  [ -d /sys/class/net/awdlmon0 ] && $D/awdl_probe ctl wlan0 ${FREQ:-5220} 0 >/dev/null 2>&1
  # give p2p0 back to Android's Wi-Fi Direct if it was our GO
  if $D/iw dev p2p0 info 2>/dev/null | grep -q P2P-GO; then
    $D/iw dev p2p0 ap stop; ip link set p2p0 down
    $D/iw dev p2p0 set type __p2pcl; ip link set p2p0 up
  fi
  echo down
  ;;
cancel)
  pkill -f "owly send"; pkill -f "owly browse"
  ;;
status)
  [ -d /sys/class/net/awdlmon0 ] && echo driver=awdl || echo driver=stock
  pgrep -x owlyd >/dev/null && echo owlyd=on || echo owlyd=off
  ip link show awdl0 >/dev/null 2>&1 && echo awdl0=up || echo awdl0=down
  ;;
receive)
  pkill -f "owly receive"
  mkdir -p $IN
  exec $D/owly receive --json --name "${2:-Scout}" --dir $IN 2>>$O/recv.log
  ;;
browse)
  exec $D/owly browse --json --no-ble --seconds "${2:-15}" 2>>$O/send.log
  ;;
send)
  t=$2; shift 2
  case "$t" in
    ??:??:??:??:??:??) exec $D/owly send --json --no-ble --mac "$t" "$@" 2>>$O/send.log ;;
    *) exec $D/owly send --json --no-ble --to "$t" "$@" 2>>$O/send.log ;;
  esac
  ;;
sendurl)
  case "$2" in
    ??:??:??:??:??:??) exec $D/owly send --json --no-ble --mac "$2" --url "$3" 2>>$O/send.log ;;
    *) exec $D/owly send --json --no-ble --to "$2" --url "$3" 2>>$O/send.log ;;
  esac
  ;;
*) die "usage: owly_ctl.sh start|stop|status|receive|browse|send|sendurl" ;;
esac
