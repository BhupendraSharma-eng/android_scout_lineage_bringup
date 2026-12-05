> Lab notes from the Scout Drop research, kept as written (paths refer to the original workstation;
> device identifiers are replaced with placeholders). Current sources: see ../README.md.

# AirDrop on scout: handoff (2026-12-04, ~19:55 IST)

Device: Moto Edge 60 Fusion ("scout"), LineageOS 24 (own build), MTK MT6878, Wi-Fi gen4m driver, KernelSU root.
Goal: AirDrop with Apple devices.

| Direction | Status |
|---|---|
| Mac → phone | **Works** (photo and PDFs verified) |
| Phone → Mac | In progress: the BLE trigger works; a TCP connect to the Mac's AirDrop server fails |

---

## 1. Hosts and access

**Phone**
- adb serial `<serial>`, over USB, which is needed for driver swaps.
- Also reachable on Tailscale at <tailscale-ip>:5555, but don't use that during Wi-Fi changes.

**Mac**
- `ssh <user>@<mac>.local`.
- The user supplies the password. Export it as `SSHPASS` and use `sshpass -e ssh -o PubkeyAuthentication=no ...`. Without that option you get "Too many authentication failures".
- The sudo password is the same: `echo "$SSHPASS" | sudo -S ...`.
- Never write the password into any file or repo.

**Router**
- 5 GHz is now on **channel 44**. The user changed it, and the router only offers Auto, 36, 40, 44 and 48.

**PC**
- Fedora, with the NDK at `~/Android/Sdk/ndk/30.0.16248370`.
- Codex CLI at `~/.local/bin/codex`, default model `gpt-6-luna`.

## 2. Repositories and where things are

**Hub repo (PUBLIC)** `~/Projects/android_scout_lineage_bringup`, branch main
- `airdrop/` was pushed in commits 8481f5e and b8de154. It holds:
  - the README (architecture, the dvzip format, channel advice)
  - `patches/wlan-core-gen4m/0001-...` (the driver)
  - `patches/owl/0001..0003`
  - `patches/opendrop/0001..0002`
  - `build/`: build_wlan.sh, devcfg.*, gen_symvers.py
  - `tools/`: build_tools.sh, awdl_probe.c
  - `phone/`: swap.sh, awdl_up.sh, airdrop_recv.sh, termux_run.sh
- Rule: no binaries, keys, logs or personal data go here.
- Never `git add` the unrelated untracked files `patches/lineage-24.0/frameworks_base/0012-...` and `frameworks_native/`.

**Device tree** `~/Projects/android_device_motorola_scout`, branch lineage-24.0
- All commits pushed, up to ea71ce8.

**Work directory** `~/Projects/scout_dump/airdrop/`
- `wlan-core-gen4m/`: git branch `scout-awdl`, the driver source with the AWDL hooks.
- `lb/`, `clang-r547379/`, `build/`:
  - `build_wlan_local.sh` builds the driver locally.
  - `wlan_awdl6.ko` is the CURRENT driver (md5 bb58a1e1119b5e44e59f855571ec1b69).
  - `all.symvers`.
- `ext/owl`: branch `scout-android`, 3 commits (Android port, channel 36, `OWL_PEER_TIMEOUT_MS`).
- `ext/opendrop`: branch `scout-android`, 2 commits:
  - chunked bodies, no pkg_resources
  - x-dvzip receive, unique hostname, `OPENDROP_REANNOUNCE`, AppleDouble cleanup, SIGUSR1 stack dump
- `tools/`: static NDK builds of libnl, libpcap, libev, iw, awdl_probe, owl. The build commands are in the hub's `tools/build_tools.sh`.
- `agents/`: Codex agent jobs (section 6).

**Commit identity**
- Name and email: `Bhupendra Sharma <BhupendraSharma-eng@users.noreply.github.com>`.
- Trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- No model IDs in commits. Push only when the user asks.

## 3. Architecture (how AWDL works on this MTK chip)

| Layer | Detail |
|---|---|
| Driver (`wlan_awdl6.ko`, replaces `wlan_drv_gen4m_6878`) | Vendor nl80211 commands, OUI 0x000ce7. Subcmd 0xA0D1 sends a raw action frame. Subcmd 0xA0D2 (`awdl_ctl`) takes `u32 freq` plus flags, where bit 0 starts the keeper. |
| Keeper | The `awdl_ctl` command starts a delayed work item that runs remain-on-channel on p2p0 every 1 s. That keeps P2P-device BSS 4 active with own MAC = the AWDL MAC (p2p0's MAC), so the hardware ACKs and accepts frames for that MAC. It shows in dmesg as `ChReq net=4 ... ChGrant ... ch=44` every second. |
| `awdlmon0` | A radiotap netdev. RX gets AWDL action frames (OUI 00:17:f2) plus data frames whose A3 is the AWDL BSSID 00:25:00:ff:94:73. TX sends via the AIS path with TA = the AWDL MAC. |
| owl | Runs on `awdlmon0` and creates the `awdl0` TAP. Its channel goes through the vendor ctl command. |
| Routing | Android policy routing needs `ip -6 route add fe80::/64 dev awdl0 table 97` and rules for prio 998 and 999; `awdl_up.sh` adds them. |
| opendrop | Runs from Termux Python, as root, through `termux_run.sh`. The Termux app uid is 10201. Installing pkg or pip as the app uid needs `su -g 10201 -G 10201 -G 3003 -G 9997 -G 20201 -G 50201 10201 -c ...` (3003 = inet group). |

Python packages installed: python 3.14, python-pillow, libarchive, openssl-tool, and opendrop 0.13 (pip). The patched `server.py` and `config.py` are copied into site-packages.

## 4. Bring-up procedure after every phone boot

1. **Load the driver: only one swap per boot, over USB.** More swaps in one boot end in a DEVAPC kernel panic.
   - Run `adb shell su -c "sh /data/local/tmp/swap.sh /data/local/tmp/wlan_awdl6.ko"`.
   - The script turns BT and Wi-Fi off, rmmod, insmod, `ctl.restart wlan_assistant`, cycles the screen for pre-cal, then turns Wi-Fi and BT back on. It logs to `/data/local/tmp/swap.log`.
   - Always `sync` and check md5 after an adb push, before any reboot. One push was corrupted by an immediate reboot.
2. Run `su -c "sh /data/local/tmp/awdl_up.sh 2a:11:22:33:44:55 44"`. This starts owl with `OWL_PEER_TIMEOUT_MS=10000` and adds the routes. The phone's awdl0 address is `fe80::2811:22ff:fe33:4455`.
3. Run `su -c "sh /data/local/tmp/airdrop_recv.sh scout"`. It starts the opendrop receiver with `OPENDROP_REANNOUNCE=3`, saves files to `/sdcard/Download/AirDrop` and logs to `/data/local/tmp/od_recv.log`.
4. On the Mac:
   - Open `/System/Library/CoreServices/Finder.app/Contents/Applications/AirDrop.app`.
   - Set "Everyone": `defaults write com.apple.sharingd DiscoverableMode -string Everyone`.
   - **Keep the AirDrop window open.** When it's closed, the Mac drops the phone as an AWDL peer: `ndp -an` loses the awdl0 entry for 2a:11:22:33:44:55, and `ping6` says "No route to host".

The Mac's awdl0 address is `fe80::<mac-eui64>`, MAC <mac-awdl-address>.

## 5. Findings

**Channels**
- Mac AWDL slots follow its infrastructure channel plus 149 and 6.
- With the router on 36, the Mac's active sequence is mostly 149:
  - Phone on 36: discovery and TLS time out.
  - Phone on 149: about 600 ms wlan RTT.
- With the router on 44, the Mac puts some AWDL slots on 44. The phone on 44 gets 26 ms wlan RTT, and Mac → phone transfers work.
- owl only accepts 6, 36, 44 or 149; channel 36 was added by our patch.

**Multicast**
- The MTK MAC drops group-addressed data for the AWDL BSSID, so the phone never hears the Mac's mDNS. allmulticast has no effect, and promisc is unsupported by the driver.
- Workaround: opendrop re-announces every 3 s; the Mac catches those announcements.
- Unicast works in both directions.
- The real fix is in the driver or firmware (a BSSID filter). Not done.

**macOS AirDrop receive protocol changes, handled in our opendrop patch**
- `/Discover` and `/Ask` bodies use `Transfer-Encoding: chunked` with no Content-Length.
- `/Upload` uses `Content-Type: application/x-dvzip`:
  - The body is an odc cpio archive (`070707`) cut into 128 KiB blocks.
  - Each block starts with a big-endian u32. If bit 31 is clear, that's the length of a zlib stream. If bit 31 is set, it's a stored (uncompressed) block of length `& 0x7fffffff`.
  - The request is not closed, because the sender waits for the reply. So stop at `TRAILER!!!`, scanning the whole block because there's zero padding, then reply 200.
  - The archive includes AppleDouble `._*` files, which we delete.
- The Android hostname "localhost" makes the Mac resolve the host on en0 and fail. We use a unique hostname `<name>-xxxx`.

**Mac AirDrop server activation**
- The Mac starts its AirDrop Bonjour server, a TLS listener on awdl0 **port 8770**, only after the BLE AirDrop advertisement.
- The advertisement is Apple manufacturer data 0x004C with body `05 12 00*8 01 00*8 00`. Zero hashes are fine for Everyone mode.
- Mac log on success: "Type 5 received ... Device in everyone mode ... Starting AirDrop Bonjour Server ... ready".

**Misc lessons**
- `pkill -f` and `pgrep -f` match their own shell. Kill by PID, or use a pattern like `opendrop rec[e]ive`.
- mksh has alias `r`, so don't name a shell function `r`.
- Mac `screencapture` over ssh fails.
- Python 3.14 has a 128 KiB file write buffer.
- The phone rebooted once on its own. The boot reason was a plain "reboot", not a panic, and the AWDL driver wasn't loaded at the time.

## 6. Codex agent fleet, phone → Mac (dir `~/Projects/scout_dump/airdrop/agents/`)

- **Shared files:** `CONTEXT.md` (shared briefing and hard rules); `phone.lock` and `mac.lock` (use with `flock` for every adb or ssh call).
- **Launch:** `cd <job>; SSHPASS=... codex exec -m gpt-6-luna --skip-git-repo-check -s workspace-write -c sandbox_workspace_write.network_access=true --add-dir <agents> --add-dir <airdrop> "<prompt>"`. Each agent writes `STATUS` and `REPORT.md`.

**Agent A `ble/`: DONE, success**
- A minimal APK `local.ble.airdrop`, installed, with BLUETOOTH_ADVERTISE and CONNECT granted via `pm grant`.
- Control it with `agents/ble/phone.sh start|stop|status`. Sources and `build.sh` are in `ble/`.
- The root `app_process` route failed: BluetoothAdapter reported off in a contextless process.
- Proven: the Mac starts its listener on awdl0:8770 within about 3 s.

**Agent B `send/`: DONE, blocked**
- Files:
  - `sender.py`: direct Discover, Ask, Upload to a known IPv6 address and port.
  - `opendrop_patch/opendrop/client.py`: Python 3.14 fixes, and builds uploads as an odc cpio archive packed into `application/x-dvzip` blocks.
  - `client.patch`.
  - `test_payload.txt` (50 KiB).
- Deployed on the phone as `/data/local/tmp/send_{opendrop,sender.py,test_payload.txt}`.
- Send command, after `phone.sh start`:
  `adb shell 'su -c "sh /data/local/tmp/termux_run.sh \"PYTHONPATH=/data/local/tmp/send_opendrop python3 -u /data/local/tmp/send_sender.py fe80::<mac-eui64> 8770 /data/local/tmp/send_test_payload.txt\""'`
- Blocker: the TCP connect to Mac port 8770 times out. In Agent B's run, the Mac received the phone's SYN and sent a SYN-ACK, staying in SYN_RCVD, but the phone never received it.

## 7. Where I stopped (phone → Mac debugging)

1. Mac → phone unicast stopped completely after about 19:30: Mac `ping6` failed, and `awdlmon0` saw 0 Mac data frames.
   - Cause: the Mac had dropped the phone as an AWDL peer, because the AirDrop window was closed.
   - Reopening the AirDrop window restored the peer (ndp `permanent R`) and ping, with 180–1190 ms RTT.
2. With the window open and the peer restored, `phone.sh start` followed by the sender still times out on connect to 8770.
3. In the last test:
   - The Mac's 8770 listener was present.
   - The phone saw 0 Mac data frames on `awdlmon0` during the connect.
   - Mac tcpdump on `tcp port 8770` captured nothing in its 20 s window, so even the phone's SYNs may not have reached the Mac this time.
   - This is not yet analysed. Repeat with the capture started before the connect, and check whether the BLE trigger or the Mac's "boost" changes its AWDL sequence away from 44.

**Suggested next steps**
1. Re-run the connect while capturing on both sides:
   - Mac: `tcpdump -i awdl0 ip6 host fe80::2811:22ff:fe33:4455`.
   - Phone: `awdl_probe monrx awdlmon0`.
   - owl log: the Mac's channel sequence at that time, from the "changed channel sequence" lines.

   Compare with the Mac-initiated path (Mac → phone 8771), which works.
2. Hypotheses:
   - (a) During its boost, the Mac's sequence is mostly 149, so frames sent in 149 slots never reach the phone on 44. The SYN-ACK is retransmitted only a few times. Fixes: a longer client connect timeout with retries, or keeping the BLE advertiser running. Agent A's run stopped it.
   - (b) The Mac sends to the phone only in slots where the phone's advertised sequence says it's available. owl advertises 44 in all 16 slots, which should be fine, but check owl's availability-window and "extension" TLVs.
   - (c) Phone → Mac SYNs go out with a TA or BSSID the Mac rejects on a new flow. Compare frames in Agent B's `send_tcpdump.log`.
3. Once TCP connects, `/Discover` → `/Ask` needs the user to click Accept on the Mac, then `/Upload` (dvzip).
   - Check sharingd logs for rejection reasons: `log show --predicate 'process == "sharingd"'`.

## 8. Other open items

- Multicast RX fix in the driver, for example programming the AWDL BSSID into a hardware BSSID slot, to drop the re-announce workaround.
- Persistence. Currently after every boot: a USB driver swap plus three scripts. Ideas: a KSU module or init service, and a share-sheet app. The user also suggested hooking into Google Quick Share's AirDrop support; it's closed GMS code, so only investigate.
- Push the hub repo again with Agent A and B results (APK source, sender, client patch) once phone → Mac works. Source only, no binaries.
- AWS build server i-01f3ffe9fa64fd9ac is stopped (no Spot capacity). The account also runs production, so touch only that instance.

## 9. Current live state (at handoff)

- **Phone:** awdl6 driver loaded this boot (the one swap is used up). owl is running on channel 44. The receiver is NOT running (stopped during tests); restart it with `airdrop_recv.sh`. The BLE advertiser app may still be started; stop it with `agents/ble/phone.sh stop`.
- **Mac:** AirDrop window open, Everyone mode.
- **Received test files** in `/sdcard/Download/AirDrop`: HWcv4FMWIAABQCh.jpeg, GenAI_Research.pdf, EVIDENCE_QUICK.pdf.

---

## 10. NEW DIRECTION (2026-12-04 ~20:00): use Google's own AirDrop stack (Quick Share + mosey_server) on our MTK radio

The user's idea: Google shipped AirDrop interop in Quick Share for Pixels, and developers have reverse-engineered it.
Research results:

### 10.1 How Google's stack is built
Source: https://github.com/thelok1s/mosey-extended (GPL-2.0; README read, scripts not yet).

- **Userspace (closed):** `mosey_server`, a native Rust binary from the Pixel 10 vendor image (often called `libmosey`).
  - Registered as binder service `com.google.pixel.service.IService/default`.
  - Driven by GMS Quick Share. It implements AWDL (election and sync), discovery, TLS, the AirDrop HTTP exchange and Apple formats, plus the UI integration through GMS and the sharewidget app.
- **Radio contract** (what mosey_server needs from the kernel):
  - A cfg80211/nl80211 wiphy named **`wonder`**. mosey-extended renames one with `iw phy phyN set name wonder`, using its `rename_phy` helper.
  - mosey_server creates a monitor netdev **`wonder0`** via `NL80211_CMD_NEW_INTERFACE`, uses `NL80211_CMD_SET_CHANNEL`, and AWDL runs on channel 149 (5745 MHz).
  - 802.11 frame I/O over **PF_PACKET / TPACKET_V3** on `wonder0` (radiotap monitor, RX and injection).
  - nl80211 **vendor commands, vendor ID 0x1A11** (the README tree shows 0x001A11):
    - subcmd 1 `set_frequency`
    - subcmd 2 `set_filter`
    - subcmd 3 `set_fixed_tx_rate`
    - subcmd 4 `set_reg`
    - subcmd 5 `get_if_mac_addr` (returns 6 bytes)

    In mosey-extended's virtual driver, 1–4 are no-ops.
  - Capabilities: NET_ADMIN and NET_RAW.
  - Module params in their driver: `mac_addr` (default 6a:b0:5d:c7:27:3d) and `phy_index`.
- **Pixel 9/10:** Broadcom bcmdhd provides "wondertap" (`wonder.ko`, DT phandle `wondertap-provider`).
- **Pixel 7/8 and non-Pixel:** mosey-extended ships `wonder_mosey_wild.ko`, a virtual mac80211 phy with **no real RF**. Its README says "proximity discovery via 802.11 scanning is unavailable", BLE may still work, and non-Pixel is "untested research".
- **mosey-extended module contents:**
  - `system/vendor/bin/mosey_server` (from the Pixel 10 vendor image)
  - `system/vendor/bin/rename_phy` (static aarch64)
  - `system/vendor/etc/init/mosey.rc`
  - `system/vendor/lib/modules/wonder_mosey_wild.ko`
  - `payload/pixel_experience_*.xml` → `/system/etc/permissions/` (GMS feature flags)
  - `sepolicy.rule`
  - `service.sh`, `customize.sh`, `uninstall.sh`, `module.prop`
  - Source dirs mentioned in the README (may not be in the repo root): `agy/ksu_wonder_module/mosey_wonder/{wonder_mosey_wild.c,Kbuild,build.sh,rename_phy.c}`, `agy/native_poc/native_poc_docs.md`, `MOSEY_CAPTURE_TEST_SUITE.md`.
  - Pixel 10 CIL policy files are listed but not integrated.
  - Do NOT spoof Build.DEVICE or MODEL (Play Integrity).
- **Their target kernel:** GKI android14-6.1 (vermagic 6.1.145-android14-11-...). Ours is **6.1.157-android14-11-g14047afecd8b-ab16012876**, Android 17, with GMS installed (com.google.android.gms).

### 10.2 Other references
- https://tarish.dev/ claims "tarish-link", an open AWDL userspace replacing libmosey, plus `tlink-hal`, under Apache-2.0.
  - It drives Google's `wonder.ko` (Broadcom only).
  - Its source links (github.com/tarish-dev/tarish-app, tarish-daemon) return 404.
  - Useful claims: AWDL on channel 149 needs a real regulatory country; AirDrop "takes the Wi-Fi radio while running" on Pixels; slot 8 is always channel 6.
- https://github.com/uamind/quickshare_airdrop is a KSU module that installs Google's Quick Share extension as a system app on Samsung. The APK is not included.
- https://github.com/Peaks2000/airdrop-for-linux is a Rust AirDrop client with experimental AWDL.
- https://github.com/Martichou/rquickshare/issues/434 is a feature request only.

### 10.3 Plan: real-RF "wonder" shim on MTK
Our driver already provides what the wonder contract needs: a radiotap monitor (`awdlmon0`) with real TX and RX for AWDL, channel control (vendor 0xA0D2 plus the ROC keeper), and the AWDL own-MAC. So:

1. **Research.**
   - Clone mosey-extended.
   - Read its virtual driver source, `rename_phy`, `service.sh`, `mosey.rc`, `sepolicy.rule` and the feature-flag XML. Find the exact flags.
   - Find exactly which nl80211 calls mosey_server makes: the capture test-suite docs, strings and imports of the binary.
2. **Extract Google binaries for LOCAL use only** (never commit to the public repo).
   - Download the Pixel 10 (blazer) factory or OTA image from developers.google.com/android/images. Work in `~/Projects/scout_dump/airdrop/pixel10/`, NOT /tmp, which is a 12 GB tmpfs.
   - Extract `vendor.img`: `mosey_server`, its rc and its sepolicy bits.
   - Possibly the Quick Share AirDrop extension APK and related permissions XML from system or product.
   - Record versions and sha256.
3. **Write `wonder_mtk.ko`.**
   - A cfg80211 wiphy named `wonder` supporting NEW_INTERFACE monitor (`wonder0`), SET_CHANNEL, and vendor 0x1A11 subcmds 1–5.
   - Back it with the gen4m AWDL hooks instead of a fake radio:
     - `wonder0` TX → the same path as awdlmon0 xmit (`awdl_tx_work_fn`)
     - RX → `awdlMonRx` also delivers to `wonder0`
     - set_frequency and SET_CHANNEL → the `awdl_ctl` logic (keeper ROC on that freq)
     - get_if_mac_addr → the AWDL MAC
   - Two possible designs:
     - (a) Add it inside our wlan driver patch as a second wiphy.
     - (b) A separate module using symbols exported from the wlan driver.
   - Build it with `build/build_wlan_local.sh` (kernel O=lb/kout, clang-r547379).
4. **KSU module.** Model it on mosey-extended: `mosey_server`, `mosey.rc`, sepolicy and the feature-flag XML, plus our module. Then test whether Quick Share offers AirDrop and sees the Mac (Mac AirDrop window open, Everyone mode).

**Risks**
- GMS may gate AirDrop by device or server-side flags.
- The MTK multicast RX gap (see §5) may still matter for mosey's mDNS.
- Pixel AirDrop on channel 149 conflicts with our router on 44. mosey's sync may need 149; tune later.
- Loading a new driver needs a USB driver swap, once per boot.

### 10.4 Codex agent C ("mosey") was launched for steps 1–2 plus a step-3 design
- Job dir: `~/Projects/scout_dump/airdrop/agents/mosey/`. Files: TASK.md, STATUS, REPORT.md, agent.log.
- It must NOT load modules, install anything on the phone, or reboot. Building code is allowed.

## 11. Plan forward (2026-12-04, after Agent C M4 smoke test)

State: phone on stock driver (clean reboot). Mac->phone works via owl+opendrop. Phone->Mac blocked: Mac sends
SYN-ACK on awdl0 (seen in Mac tcpdump) but phone never receives it. Mosey shim (branch scout-wonder): wiphy
`wonder`, `wonder0`, ch149 ROC proven on device; vendor subcmds 2/5 return -EINVAL (subcmd 2 is a no-op, so
the error is raised by cfg80211 before doit -> suspect WIPHY_VENDOR_CMD_NEED_WDEV wdev lookup).

Principle: both stacks die on the same radio-layer gaps, so fix the radio first, using the open stack
(owl/opendrop) as the debugger, then move to Mosey as the end product. Every phone boot = one driver swap,
so batch experiments into one "debug driver" per boot.

Phase A (no phone, parallel):
 A1 Static RE of pixel10 libmosey_daemon_ffi.so / mosey_server: exact nl80211 vendor message layout
    for OUI 0x001A11 subcmds 1-5 (attr ids, NLA vs raw, reply format), which ifindex/wiphy it targets,
    and how often set_frequency is called (per-slot hopping vs fixed). Also GMS-side enablement
    (feature/phenotype flags, model gating).
 A2 Debug driver: drop NEED_WDEV on wonder vendor cmds, printk at every vendor doit + set_channel,
    rate-limited RX/TX counters in debugfs/sysfs, multicast experiment knob (A3/BSSID of P2P BSS set to
    AWDL BSSID 00:25:00:ff:94:73 so group-addressed AWDL frames pass the MAC filter), RX filter knob.
Phase B (one boot): SYN-ACK hunt. PC AIC8800 monitor sniffing ch44 then 149 during a phone->Mac connect:
    record channel, RA/TA/A3 of the Mac's SYN-ACK. Fix accordingly (widen awdlmon filter, or follow the Mac's
    data channel). Same boot: multicast knob test (does phone see Mac mDNS?).
Phase C: owl+opendrop both directions working -> baseline. Package as KSU module that overlays the vendor
    wlan ko at boot (no runtime swap) -- verify load timing vs KSU mount first.
Phase D: Mosey on the proven radio: vendor contract from A1, set_frequency policy (pin to AP channel 44 when
    associated), KSU module with mosey_server/VINTF/sepolicy/MoseyApp, GMS flags, test Quick Share <-> Mac.
Phase E: product: single KSU module, fallback share-target app for opendrop if Mosey is gated, push source
    (no Google binaries) to hub.

## 12. Pivot (2026-12-04): Owly instead of Mosey RE
User asked for an open-source path. Mosey RE stopped. Findings kept: Pixel 10 mosey drives the radio with string
"ART_*" commands (ART_SET_CHAN <ch> 5g 80, ART_TX_RATE, ART_BSSID, ART_GET_IF_ADDR) over SIOCDEVPRIVATE+1
(android_wifi_priv_cmd {buf,used_len,total_len=1024}) on wlan0, plus nl80211 on wiphy "wonder"/iface
"wonder0"/"radiotap0"; the mosey-extended OUI 0x001A11 contract does not match Pixel 10.
New plan: port t4t5/owly (Rust, MIT, ext/owly @9d4b0fe) to Android. Its "shared" mode = our design (stay on AP
channel, inject with station MAC). Likely root cause of phone->Mac SYN-ACK loss: owl advertises a hopping
channel sequence, so the Mac sends to us in slots we're not on 44; Owly advertises only the AP-channel slots
(AWDL-12), pings peers so Apple learns the neighbor (OWLY-2), and holds early SYNs (AWDL-18).

## 13. 2026-12-04 night: banked state (Owly, speed, standalone attempts)

- **Working (banked):** phone↔Mac AirDrop in shared mode. Phone→Mac 20 MB at ~1.8 MB/s (wlan_awdl7+ data-queue TX at
  radiotap rate, tx_rate mcs7-sgi); Mac→phone ~1.3 MB/s. Snapshot: ~/Projects/scout_dump/milestone_20261204_airdrop.
  Hub: airdrop/patches/owly (3), airdrop/patches/wlan-core-gen4m (8), airdrop/phone/owly, airdrop/app (WIP).
- **Front end interface:** `owly_ctl.sh` + `owly --json` (JSON lines; receive takes accept/decline on stdin).
  App WIP in hub airdrop/app (Owly.java, Ble.java, DropService.java). Plan: priv-app in ROM, takes over the
  share sheet's Nearby button (settings secure nearby_sharing_component is GMS Quick Share now), forwards
  Android targets to Quick Share.
- **Gotchas:** swap.sh kills the BLE advert (force-stop + start the app); Mac must be awake + unlocked; owlyd
  refuses radio.toml with duplicate keys; `pkill -f <script>` inside `su -c "...<script>..."` kills the caller.
- **Standalone (no Wi-Fi) findings, driver branch scout-awdl-standalone:** AIS drops TX when disconnected;
  P2P device BSS 4 refused by kalHardStartXmit (>= MAX_BSSID_NUM); P2P GO on p2p0 (iw __p2pgo + ap start, MAC =
  AWDL MAC) gives active BSS 1 ch44; kalGetEthDestAddr garbage DA for 802.11 frames fixed for non-AIS; unicast
  with no STA_REC → BMC entry kept unicast. Still nothing reaches the Mac's awdl0. Next idea: AC queue instead
  of BMC queue (GO BMC likely held to DTIM). Apple devices put extra slots on their infra channel, not 149.
- **Large Mac→phone transfer (372 MB) stalled** with no failure event; not investigated.
- **Google (Pixel 10):** mosey_server + Broadcom "wonder" monitor + ART_* channel commands; reportedly takes the
  radio to 149 during AirDrop (no per-slot hopping either).

## 14. 2026-12-05: no-Wi-Fi AirDrop works
wlan_awdl17 (commit 4c4d134, hub patch 0009). GO on p2p0, awdl_ctl flags 50 = 2|16|32. Fixes: STA_REC per AWDL peer on the GO (firmware held the BMC entry: pending grew, no TXS); RX rebuild of 802.3-translated frames carrying the 00:17:f2 SNAP; multicast also unicast to each peer (BMC drains only after DTIM); GO mgmt frames without a channel. Verified both ways, md5. ch149: 10 MB/12 s, RTT 30-130 ms; ch44: 22 s, RTT 300-440 ms.

## 15. 2026-12-05 late: banked
RX peer registration + TX status totals (8509f44, hub 0010), owly pacing (457ebc1, hub owly/0004, unmeasured). Speed analysis, open issue and next steps: AIRDROP_KNOWLEDGE.md (full knowledge dump). Hub 93a9a74.
