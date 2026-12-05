# AWDL / AirDrop on scout (MediaTek gen4m Wi-Fi)

## Where everything lives (Scout Drop, 2026-12-05)

Scout Drop ships in the ROM as an opt-in system_ext feature (`SCOUT_SCOUTDROP=true`, on in release 20261205).

| Piece | Repository | Branch |
|---|---|---|
| Wi-Fi driver with AWDL (GPL-2.0; source of the module in the ROM's vendor_dlkm) | [motorola-scout/android_kernel_modules_wlan_core_gen4m](https://github.com/motorola-scout/android_kernel_modules_wlan_core_gen4m) | `scoutdrop` |
| Owly + `scoutdropd` daemon and `scoutdrop` CLI (MIT) | [motorola-scout/owly](https://github.com/motorola-scout/owly) | `scoutdrop` |
| Android app (share sheet, receive tile) | [motorola-scout/android_packages_apps_ScoutDrop](https://github.com/motorola-scout/android_packages_apps_ScoutDrop) | `lineage-24.0` |
| ROM integration (init, sepolicy, config) | [motorola-scout/android_device_motorola_scout](https://github.com/motorola-scout/android_device_motorola_scout) `docs/scoutdrop.md` | `lineage-24.0` |
| Pinned reproducible build, patch series, vendor_dlkm builder | this directory: `build.sh`, `scoutdrop.lock`, `patches/`, `tools/` | `main` |
| Research notes | `docs/AIRDROP_KNOWLEDGE.md`, `docs/HANDOFF.md`, `INCLUSION_PLAN.md` | `main` |

The sections below are the original bring-up log.

This is experimental work to bring up Apple Wireless Direct Link (AWDL) on the Moto Edge 60 Fusion. The
goal is AirDrop with Macs and iPhones, using [owl](https://github.com/seemoo-lab/owl) for AWDL and
[opendrop](https://github.com/seemoo-lab/opendrop) for AirDrop. The idea came from
[qualcomm-airdrop](https://github.com/Th0rgal/qualcomm-airdrop), but the MTK chip needs a different approach.

**Status (2026-12-04):** AirDrop works in both directions with a Mac, through a port of
[Owly](https://github.com/t4t5/owly) (Rust) to Android. Owly replaces owl and opendrop.

| | Result |
|---|---|
| Phone → Mac | Works. 20 MB at about 1.8 MB/s (`tx_rate = "mcs7-sgi"`, driver patches 0001–0002); it was 0.115 MB/s before the data-queue patch. md5 verified. |
| Mac → phone | Discovery, the accept prompt and transfers work at about 1.3 MB/s. A 372 MB transfer stalled once (not yet investigated). |
| Phone without Wi-Fi | Works both ways (patch 0009, `awdl_ctl` flags 50), phone not connected to any network, md5 verified. On channel 149 (default): phone → Mac 10 MB in 12 s including the accept. On 44: 10 MB in 22 s; Mac → phone 31.7 MB in 38 s. See "Running without Wi-Fi" below. |

Speed is limited by channel overlap. During a transfer the Mac spends only about 8 of its 16 AWDL slots on
the AP's channel (44); the rest are on 149, its AirDrop home channel. A router on 149 should roughly double
the speed (untested). A-MSDU (`tx_amsdu`) made it slower.

Phone → Mac needs the BLE AirDrop advert (Agent A's `local.ble.airdrop` app for now). Without it the Mac
answers port 8770 with a TCP reset. Every driver swap toggles Bluetooth, which stops the advert, so
force-stop and restart the app after a swap.

The approach changes the Wi-Fi driver module only. It needs root (KernelSU) and a one-off `insmod` of
the rebuilt driver. Nothing is flashed.

## Why a driver change is needed

Each of these was measured on the device:

| Obstacle | What happens | What we do |
|---|---|---|
| cfg80211 `mgmt_tx` checks (GKI, can't patch) | STA vifs only send to the connected BSSID. P2P-device and NAN vifs refuse vendor action frames. | A driver vendor command (OUI `0x000ce7`, subcmd `0xA0D1`) passes raw frames straight to the driver's mgmt TX path. |
| Hardware ACK filter | The MAC only ACKs, and only accepts ACKs, for addresses of an *active* firmware BSS. | Set p2p0's MAC to the AWDL address and keep a remain-on-channel running on p2p0. This keeps the P2P device BSS (index 4) active with that own MAC. |
| RX of AWDL action frames | `cfg80211_rx_mgmt` delivers each frame only to the first matching registration, so wpa_supplicant swallows them. | The driver copies AWDL action frames (OUI `00:17:f2`), and data frames whose A3 is the AWDL BSSID, to a radiotap netdev `awdlmon0`. |
| MTK sniffer mode | Global. It diverts all RX and kills STA. | Not used. `awdlmon0` gives owl a pcap/injection interface instead. |
| owl on Android | It uses nl80211 monitor/channel calls the driver doesn't offer, and `/dev/net/tun`. | Patched: channel changes go through vendor subcmd `0xA0D2`, and it falls back to `/dev/tun`. |

Vendor subcmd `0xA0D2` (`awdl_ctl`) takes `u32 freq` followed by a flags byte; bit 0 starts the remain-on-channel keeper. It creates `awdlmon0`
on first use. Frames written to `awdlmon0` (radiotap + 802.11) go out on the AIS (wlan0) path,
with TA set to the AWDL MAC.

## Layout

- `patches/wlan-core-gen4m/`: driver patch, for Motorola tag `MMI-A171VCH.41-15` of
  `vendor/mediatek/kernel_modules/connectivity/wlan/core/gen4m`.
- `patches/owly/`: the Android port of Owly (on top of 0.5.0, 9d4b0fe), `--json` output for a front end,
  and `standalone_freq` (experimental).
- `patches/owl/` (previous approach): the Android port of owl, channel 36 support, and a configurable peer timeout
  (`OWL_PEER_TIMEOUT_MS`).
- `patches/opendrop/` (previous approach): receiving from current macOS. It handles chunked request bodies, the
  `application/x-dvzip` upload format (below), a unique mDNS host name on Android, and periodic
  re-announcement (`OPENDROP_REANNOUNCE`).
- `build/`:
  - `build_wlan.sh`: out-of-tree build of `wlan_drv_gen4m_6878.ko`.
  - `devcfg.vars`, `devcfg.cflags`: the device Kconfig, passed on the command line.
  - `gen_symvers.py`: rebuilds a `Module.symvers` from the phone's own modules' `__versions`. This is
    how we get the GKI CRCs; all of them match the shipped module.
- `tools/`:
  - `build_tools.sh`: static NDK builds of `iw`, `awdl_probe` and `owl`, with libnl, libpcap and libev.
  - `awdl_probe.c`: nl80211 and vendor-command probe tool (`tx`, `rawtx`, `rx`, `roc`, `ctl`, `monrx`, `montx`).
- `phone/owly/`: what runs on the phone with Owly. `owly_ctl.sh` (start, stop, status, receive, browse, send,
  sendurl, cancel; the app's interface), `owly_up.sh` (brings AWDL and owlyd up), `owly_recv.sh`,
  `radio.toml`, `drivers.toml`, `bus.conf` (a private D-Bus system bus, using Termux's `dbus-daemon`).
- `app/`: the Scout Drop app (unfinished, see `app/README.md`).
- `phone/` (previous approach):
  - `swap.sh`: reloads the Wi-Fi driver in place.
  - `awdl_up.sh`: brings up AWDL and starts owl.
  - `airdrop_recv.sh`: starts the opendrop receiver. It uses Termux's Python through
    `termux_run.sh`, and needs `pkg install python python-pillow libarchive openssl-tool` and
    `pip install opendrop`, with `patches/opendrop` applied to the installed package.

## Running it

1. Build the driver with `build/build_wlan.sh` and the tools with `tools/build_tools.sh`.
2. Before loading, check the module: `.gnu.linkonce.this_module` must be `0x440` bytes, the same as the
   shipped module. This needs `DEBUG_INFO_BTF` kept on. A size mismatch panics in `mod_sysfs_setup`.
3. Push the module and tools to `/data/local/tmp`. Run `sync`, then compare md5 sums: a reboot right
   after a push has corrupted a module.
4. Over **USB** adb, as root, run `sh swap.sh /data/local/tmp/wlan_awdl.ko`. Wi-Fi adb drops during the swap.
5. Run `sh awdl_up.sh [awdl-mac] [channel]`. The defaults are a locally administered MAC and channel 149.
   You should get an `awdl0` interface with a link-local IPv6 address.
6. Run `sh airdrop_recv.sh [name]` and send from the Mac's AirDrop window.

Swapping the driver has quirks:

- **Do only one swap per boot.** Repeated `rmmod`/`insmod` of the driver ended in a DEVAPC violation
  panic after about five swaps. A reboot restores the stock driver.
- conninfra only re-runs Wi-Fi pre-calibration on screen-on, and only when both BT and Wi-Fi are off.
  `swap.sh` handles both conditions.
- `setprop ctl.restart wlan_assistant` replays NVRAM, so the new module registers its chrdev and
  conninfra callbacks.

## Channel choice

The phone's radio sits on one channel. The keeper can't hop on AWDL's 16 TU slot schedule, so the
AWDL channel has to overlap both the AP and the Mac's sequence:

- A Mac whose AP is on 36 spends most AWDL slots on 149 while it's active. With the phone on 36,
  the TLS handshakes time out. With the phone on 149, the AP link suffers (about 600 ms RTT).
- With the AP on **44**, the Mac puts AWDL slots on 44. The phone then runs `awdl_up.sh <mac> 44`
  with no AP penalty (26 ms RTT), and transfers work. Use 44 if the router allows it.

## The `x-dvzip` upload format

Current macOS uploads `Content-Type: application/x-dvzip` and no longer uses `x-cpio`. The body
is an odc cpio archive cut into 128 KiB blocks. Each block starts with a big-endian `u32`:

- If bit 31 is clear, the field is the length of a zlib stream.
- If bit 31 is set, the low 31 bits are the length of a stored (uncompressed) block.

The request isn't closed after the last block, because the sender waits for the response. The
receiver therefore stops at the cpio `TRAILER!!!` entry. The archive also carries AppleDouble
`._*` files.

## Known limits

- The A3/BSSID filter on RX data is the fixed AWDL BSSID `00:25:00:ff:94:73`.
- Android policy routing has no route for `awdl0`. `awdl_up.sh` adds table 97 and rules for it.

## Running with Owly

1. Build the driver with patches 0001–0010 (`build/build_wlan.sh`) and swap it in as above. Patches 0003–0008
   only change behaviour when `awdl_ctl` is given flags above 1, so connected mode is the same as with 0002.
2. Cross-build Owly with the NDK (`cargo build --release --target aarch64-linux-android -p owly-cli -p owlyd`)
   and push `owly`, `owlyd`, `awdl_probe`, `iw` and `phone/owly/*.sh` to `/data/local/tmp`; put `radio.toml`,
   `drivers.toml` and `bus.conf` in `/data/adb/owly`.
3. With Wi-Fi connected (ideally on the Mac's channel) or disconnected (Wi-Fi still on), run `sh owly_ctl.sh start`, then
   `sh owly_ctl.sh browse` / `send <mac-or-name> <file>` / `receive <name>`. Each prints JSON lines.

## Running without Wi-Fi (experimental)

- With the station disconnected, the driver drops everything sent on the AIS BSS ("ais status is not
  connected"). The P2P device BSS (index 4) has no hardware BSS, so the data queue refuses it.
- `owly_up.sh` therefore starts a P2P GO on `p2p0`, on the AWDL address (`iw dev p2p0 set type __p2pgo`,
  `iw dev p2p0 ap start`), and sets `awdl_ctl` flags 50 on it. That gives an active BSS 1 on the chosen
  channel. Patches 0006–0007 send AWDL frames on it; `kalGetEthDestAddr` used to read an Ethernet DA from these
  802.11 frames, so they were dropped for having no STA_REC.
- Patch 0009 makes it work:
  - The firmware holds the GO's BMC entry while it has no clients: frames queued forever with no TX status.
    Flag 16 gives each unicast AWDL peer a STA_REC (and WTBL) on the GO, so frames to it go out and are ACKed.
  - Frames from a peer with a WTBL arrive translated to 802.3 and went up `p2p0`. The RX hook now recognises
    Apple's AWDL SNAP (`aa aa 03 00 17 f2`) in them and rebuilds the 802.11 frame for `awdlmon0`.
  - The GO's BMC queue only drains after its DTIM beacons, rarely while the Mac listens on our channel, so mDNS
    went unanswered. Flag 32 also sends each multicast AWDL data frame as unicast to every peer.
  - GO management frames go on its own BSS, not the P2P device's off-channel path (status 3).
- Patch 0010 registers a peer as soon as one of its AWDL action frames arrives (before, discovery waited for
  owly's first unicast and was flaky), and makes each `awdl_ctl` print per-status AWDL TX totals.
- Speed: on ch149 the data phase runs at about 1.27 MB/s. About 1.3% of unicast frames fail after 30 retries,
  because a burst handed to the radio late in a shared slot is still going out after the peer has left. Each
  loss costs a TCP retransmission and halves the window. Owly patch 0004 adds optional pacing
  (`tx_air_ahead_us` in `radio.toml`, off by default) that keeps the radio's queue short and stops before the
  slot ends; it is not yet measured. Larger gains would need A-MPDU towards the peer and an 80 MHz GO.
- Channel: 149 (`standalone_freq = 5745`, the default) is the Mac's AirDrop home channel. There the ping RTT
  is 30–130 ms; on 44 it was 300–440 ms. Android also sends some IPv6 (MLD, mDNS) out of `p2p0` while it is
  a GO.
- An Apple device on Wi-Fi puts its extra AWDL slots on its own infra channel, not on 149. A standalone phone
  should follow the peer's busiest channel.
