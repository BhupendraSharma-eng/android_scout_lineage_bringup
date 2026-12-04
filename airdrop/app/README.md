# Scout Drop (unfinished)

The planned front end for AirDrop on scout. It drives `phone/owly/owly_ctl.sh` as root and reads its JSON lines.

Done:
- `Owly.java`: runs `owly_ctl.sh` through `su`, streams JSON events, and sends accept/decline on stdin.
- `Ble.java`: the BLE AirDrop advert (Agent A's version-1 payload).
- `DropService.java`: the foreground service. It handles receive on/off, accept/decline notifications,
  received-file and link notifications, sending with progress, and gives the radio back when idle.

Not written yet: `MainActivity`, `ShareActivity` (share target and device picker), `ReceiveTile`, and the build
script. The plan is to build it into the ROM as a platform-signed priv-app that takes over the share sheet's
Nearby button and hands Android devices on to Quick Share. In the ROM the daemon would replace `su`.
