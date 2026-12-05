# Scout Drop: plan for including AirDrop in the ROM

Status 2026-12-05: AirDrop to and from Macs works on scout through root and hand-run scripts, in both modes.
- **Shared mode** (phone on Wi-Fi): about 1.8 MB/s.
- **GO mode** (no Wi-Fi): 1.9 MB/s when the Mac is not on Wi-Fi. When the Mac is on Wi-Fi, losses rise to about
  1.3 %, because it spends part of its time on its own access point's channel.

This plan moves the feature into the ROM. The design keeps the experiment loop we use today (hot-swap the driver
and binaries, edit config, A/B test) working on a release build.

## 1. Design principles

1. **Off means stock.** With the feature off, the phone must behave exactly like a build without it. The driver's
   AWDL paths stay inert until the daemon sends `awdl_ctl`. No daemon runs, and nothing advertises over BLE.
2. **One switch to fall back.** If Wi-Fi regresses, a single property returns the phone to the stock driver
   without reflashing (§3.1).
3. **Every layer can be replaced by itself.** The driver, the daemon, the app and the config each live at one
   stable path. One file can be swapped (a KSU bind or `rmmod`/`insmod`) without rebuilding the others. The
   versioned interfaces between layers (§4) make mixing old and new parts safe.
4. **Tuning lives in data, not code.** Channel, flags, rate, pacing and mode come from a writable config with
   ROM defaults. A tuning experiment needs no build at all.
5. **Measure by default.** Every transfer leaves a record of size, time, retransmits and TX status. Today's A/B
   test then becomes reading a file.
6. **Ship off by default** until the acceptance matrix (§7) passes, then make it a user-facing toggle.

## 2. Components and where they live

| Layer | Today (dev) | In the ROM | Replaced during experiments by |
|---|---|---|---|
| Wi-Fi driver | `wlan_awdlN.ko` hot-swapped from /data/local/tmp | Patched `wlan_drv_gen4m_6878.ko` in vendor_dlkm. Stock copy kept as `wlan_drv_gen4m_6878_stock.ko` | `swap.sh` with a test .ko (unchanged) |
| AWDL control (`awdl_probe`, `iw`) | Static binaries in /data/local/tmp | Phase 1: `/vendor/bin/scoutdrop/{awdl_probe,iw}`. Phase 2: native nl80211 inside the daemon | Bind-mount, or a `[paths]` override in config (root only) |
| Daemon | `owlyd`, plus a private dbus-daemon from Termux | `/vendor/bin/scoutdropd`, which is owlyd with no D-Bus daemon (zbus peer-to-peer over a unix socket); init service `scoutdropd` | KSU bind of `/vendor/bin/scoutdropd`, then `stop`/`start scoutdropd` |
| CLI | `owly` + `owly_ctl.sh` (shell) | `/vendor/bin/scoutdrop` (the `owly` CLI, same JSON) is the daemon's control client and the adb test harness | Same as the daemon |
| Orchestration | `owly_up.sh` / `owly_ctl.sh` / `go2.sh` | Inside the daemon: mode selection, GO bring-up, routing, cleanup | Config keys and the `set` command |
| Config | `/data/adb/owly/radio.toml` | Defaults in `/vendor/etc/scoutdrop/radio.toml`, merged with an override in `/data/vendor/scoutdrop/radio.toml` | Edit the override, then `scoutdrop reload` |
| BLE advert | `local.ble.airdrop` test app | Inside the Scout Drop app (`Ble.java`) | Rebuild or `adb install -r` the app (system app update) |
| App | `airdrop/app` (service only) | `/system_ext/priv-app/ScoutDrop`, platform-signed: main screen, share target, QS tile, receive flow, developer screen | `adb install -r` an update over the system app |
| Share sheet | GMS Quick Share | `config_defaultNearbySharingComponent` points to Scout Drop, which forwards Android targets to Quick Share | Overlay toggle (RRO), disabled with `cmd overlay` |

Binaries (.ko, Rust builds) go in the **private** vendor tree as prebuilts, with a manifest of their source
commits. Their sources stay public as patches in this hub (`airdrop/patches/`), per the no-binaries rule. A
`build.sh` in the hub rebuilds every prebuilt from pinned commits.

## 3. Platform integration

### 3.1 Driver
- Rebuild vendor_dlkm from the stock image:
  - unpack the erofs image;
  - replace `wlan_drv_gen4m_6878.ko` with the patched build;
  - add the stock copy as `wlan_drv_gen4m_6878_stock.ko` (not listed in `modules.load`);
  - repack as erofs.
- Keep shipping it as `BOARD_PREBUILT_VENDOR_DLKMIMAGE`, so the build adds the AVB hashtree.
- A script (`tools/build_vendor_dlkm.sh`) makes this repeatable for each new driver build.
- **Fallback:** `persist.vendor.scoutdrop.driver=stock`. On `sys.boot_completed`, a vendor rc runs
  `scoutdrop-swap` (today's swap.sh, made native) to load the stock module, and Wi-Fi comes back stock.
  - It is slower to boot, but needs no flashing.
  - It also covers a bad driver in an OTA: the user flips the property over adb and reboots.
- Check before shipping:
  - with the feature idle, Wi-Fi throughput, roaming, hotspot, Wi-Fi Direct and sleep current equal stock (§7);
  - the AWDL code is reachable only through vendor command 0xA0D2.

### 3.2 Daemon service (`scoutdropd`)
- init service in class `late_start`, `disabled`, started on demand: the app sets `vendor.scoutdrop.run=1`, and an
  rc trigger runs `start scoutdropd`. It stops on `=0`, and also when idle for N minutes.
- Runs as `user wifi`, `group wifi inet net_admin net_raw`, `capabilities NET_ADMIN NET_RAW`.
  - It needs nl80211 vendor commands, packet sockets on `awdlmon0`, TUN for `awdl0`, and v6 routing rules.
- Socket: `/dev/socket/scoutdrop` (`socket scoutdrop stream 0660 wifi system`).
  - One JSON-lines protocol (§4) for the app and the adb harness.
- State and logs go in `/data/vendor/scoutdrop/`: config override, transfers.jsonl, owlyd log with rotation,
  last-N kmsg `awdl` lines.
- Received files go to `/sdcard/Download/AirDrop`.
  - Written through the app (MediaStore), not by the daemon. The daemon hands over fds or a staging path in
    `/data/vendor/scoutdrop/in`.
  - This avoids giving a vendor daemon access to shared storage.

### 3.3 SELinux
- New domain `scoutdropd` with `scoutdropd_exec`, `scoutdrop_data_file`, `scoutdrop_socket`, and property
  `vendor_scoutdrop_prop`.
- Needs, in order of discovery:
  - `netlink_generic_socket` (nl80211);
  - `packet_socket` (monitor);
  - `tun_device`;
  - `netlink_route_socket` with nlmsg_write (addresses, rules);
  - `self:capability { net_admin net_raw }`.
- The ROM is a `user` build with enforcing SELinux, so policy is developed by the usual loop:
  - live `dd` of `precompiled_sepolicy` to `/sys/fs/selinux/load` on a rooted phone;
  - ftrace `avc:selinux_audited` for hidden denials.
- Policy is final before the feature ships, so the "off by default" stage is also the time to collect denials.

### 3.4 Networking with netd
- The `awdl0` routing (table 97, `oif`/`iif` rules) is done by the daemon today.
- Watch for netd flushing it on network changes. The daemon re-asserts the rules on every link event (it already
  loops).
- Phase 2: register `awdl0` as a local-only interface through netd, the way tethering does, so netd owns the rules.

### 3.5 Coexistence
- The GO mode takes `p2p0`. The daemon must give it back on Wi-Fi Direct, hotspot or Nearby use.
  - The app listens for `WIFI_P2P_STATE_CHANGED` and tethering changes and sends `stop`.
  - The daemon refuses GO mode while `p2p0` is not in client mode.
- Mode selection (today's rule, now in the daemon):
  - Wi-Fi connected: shared mode on the AP channel (flags 1);
  - otherwise: GO on `standalone_freq` (149, flags 50).
  - New option `mode = auto|shared|go`, so experiments can force a mode.

### 3.6 App (`ScoutDrop`, priv-app, platform certificate)
- `DropService` (exists): receive on/off, accept/decline notifications, send progress, gives the radio back when
  idle.
- `ShareActivity`: SEND/SEND_MULTIPLE target. Browse, pick a device, send, show progress.
- `ReceiveTile`: QS tile, "Everyone for 10 minutes", like Apple's.
- `MainActivity`: on/off, device name, received files, last-transfer stats.
- **Developer screen** (hidden, tap the version 7×):
  - shows mode, channel, flags, tx_rate, pacing and BLE state;
  - "Run A/B": send the same file N times per setting and tabulate;
  - "Export diagnostics" zips `/data/vendor/scoutdrop` plus dumpsys.
- Nearby integration in phase 2, after checking that Android 17's IntentResolver still honours
  `config_defaultNearbySharingComponent`.

## 4. Interfaces (versioned, so layers can be swapped independently)

- **Socket protocol** (`/dev/socket/scoutdrop`, JSON lines, `{"v":1,...}` on connect). The commands are today's
  `owly_ctl.sh` verbs:
  - `start`, `stop`, `status`, `browse`, `send`, `sendurl`, `receive`, `cancel`, with the same events
    (`found`, `asking`, `accepted`, `progress`, `result`, `request`, `received`, `failed`).
  - Added for experiments:
    - `get`/`set <key> <value>`: runtime config, optionally `persist`;
    - `reload`;
    - `stats`: TX-status totals, peer list with RSSI and schedule, current mode/channel;
    - `log <level>`.
- **Driver interface**: vendor command 0xA0D2 (`u32 freq` + flags byte) and `awdlmon0`.
  - The flags are listed in README §speed.
  - New flags must be opt-in bits, so an old daemon on a new driver keeps working, and vice versa.
  - The daemon reads a driver version from `/sys/module/wlan_drv_gen4m_6878/parameters/awdl_version` (to add) and
    disables features the driver lacks.
- **Config schema**: TOML with defaults in /vendor and overrides in /data. Unknown keys are logged and ignored.

## 5. How experimenting works on a release build

| Experiment | How |
|---|---|
| New driver build | `swap.sh new.ko` (same as now). The daemon notices `awdlmon0` is gone, waits, and rebuilds. A reboot returns the shipped driver |
| New daemon or CLI build | KSU module or `mount --bind` over `/vendor/bin/scoutdropd`, then `stop scoutdropd; start scoutdropd` |
| Channel, flags, rate, pacing, mode | `scoutdrop set standalone_freq 5180 persist`, or edit `/data/vendor/scoutdrop/radio.toml` and `reload` |
| A/B speed test | Developer screen "Run A/B", or `scoutdrop bench --file X --runs 3 --vary tx_air_ahead_us=0,4000` (CLI subcommand that drives the socket and writes `transfers.jsonl`) |
| App change | `adb install -r` (updated system app), or rebuild only the app module |
| Kill everything | `setprop vendor.scoutdrop.run 0`, or toggle off in the app. `persist.vendor.scoutdrop.driver=stock` for the driver |

Root (KSU) stays the tool for binary swaps. The ROM never executes code from `/data`, because that breaks user-build
neverallows and would be a security hole. Config is the only thing read from `/data`.

## 6. Phases

**P0 — groundwork (no ROM change yet)**
1. `airdrop/build.sh`: reproducible builds of driver, owly/owlyd, awdl_probe and iw from pinned commits. Outputs
   plus a manifest go to the private vendor prebuilts.
2. Owly: replace the D-Bus daemon with a zbus peer-to-peer connection over a unix socket (owlyd listens, the CLI
   connects). Move `owly_up.sh`/`owly_ctl.sh` logic into owlyd (mode selection, GO bring-up, routing, cleanup).
   Host tests and a phone test via KSU.
3. Driver: add the `awdl_version` module parameter, and audit that the patches are inert when idle.

**P1 — beta in the ROM, off by default**
1. vendor_dlkm with the patched driver plus stock copy, and the fallback property.
2. `scoutdropd` init service, socket, `/data/vendor/scoutdrop`, SELinux domain (collect denials while off by
   default; nothing runs unless started).
3. ScoutDrop priv-app: DropService, ShareActivity, ReceiveTile, MainActivity, developer screen.
4. Acceptance matrix (§7) on the beta build, then a toggle in Settings → Connected devices.

**P2 — polish**
- Share-sheet Nearby slot (forwarding Android targets to Quick Share).
- netd-owned `awdl0`.
- Native nl80211 (drop `iw`/`awdl_probe`).
- Contacts-only receive is out of scope; Apple's contact hashing needs an Apple ID.

**P3 — performance, all as config or driver flags behind §5**
- Follow the peer's AWDL schedule: send only in its availability windows on our channel. This is today's top lever.
- A-MPDU with Block Ack towards the Mac.
- An 80 MHz GO on 149.
- Put the GO on the Mac's AP channel when it has one.

## 7. Acceptance matrix (before turning it on by default)
- **Idle (feature off, patched driver):** Wi-Fi throughput, roaming, hotspot, Wi-Fi Direct, Quick Share and
  overnight sleep current, against the stock driver.
- **Function:** {shared, GO} × {phone→Mac, Mac→phone} × {small, 1 GB} with md5. Mac on and off Wi-Fi.
  iPhone if available.
- **Robustness:**
  - Wi-Fi toggled mid-transfer;
  - airplane mode;
  - BT toggled (the BLE advert must recover);
  - screen off;
  - the 372 MB stall reproduced and fixed;
  - daemon killed mid-transfer;
  - a driver swap while running.
- **Security:**
  - no listening port while receive is off;
  - received files only through the accept prompt;
  - no new permissive domains;
  - neverallow checks pass.
- **Upgrade:** OTA from the previous release with the feature on, including the fallback property.

## 8. Risks
- **A driver regression affects all Wi-Fi use.** Mitigations: the fallback property, idle inertness, and the
  idle-test matrix.
- **netd or Android updates may fight our `awdl0` routing.** Mitigation: re-assert rules now, netd registration
  in P2.
- **Apple protocol changes.** Mitigations: Owly upstream; the protocol version is logged per transfer.
- **Naming.** Name the feature "Scout Drop" in the UI. It interoperates with AirDrop.
