#!/system/bin/sh
# Start the opendrop receiver (Termux python, patched opendrop) on awdl0.
# Files land in /sdcard/Download/AirDrop. Run as root after awdl_up.sh.
NAME=${1:-scout}; OUT=/sdcard/Download/AirDrop
for p in $(pgrep -f 'opendrop rec[e]ive'); do kill $p; done; sleep 1
mkdir -p $OUT
nohup sh /data/local/tmp/termux_run.sh "cd $OUT && OPENDROP_REANNOUNCE=3 opendrop receive -i awdl0 -n $NAME -d" \
  > /data/local/tmp/od_recv.log 2>&1 &
sleep 4; grep -E "Announcing|Starting" /data/local/tmp/od_recv.log
