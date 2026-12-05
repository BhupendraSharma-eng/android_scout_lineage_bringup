> Lab notes from the Scout Drop research, kept as written (paths refer to the original workstation;
> device identifiers are replaced with placeholders). Current sources: see ../README.md.

# AirDrop on scout: everything we know (2026-12-05)

Moto Edge 60 Fusion ("scout", MediaTek MT6878, gen4m Wi-Fi, LineageOS 24 / Android 17, KernelSU) talking
AirDrop to Apple devices with Owly (Rust AirDrop/AWDL stack) and a patched Wi-Fi driver.
Companion files: `HANDOFF.md` (chronological log, §1–14), the hub `airdrop/README.md` (public summary).

## 1. Status

| What | State | Numbers (md5 verified) |
|---|---|---|
| Phone → Mac, Wi-Fi connected (shared mode) | Works | 20 MB at ~1.8 MB/s (mcs7-sgi); home AP on ch44 |
| Mac → phone, Wi-Fi connected | Works | ~1.3 MB/s; one 372 MB transfer stalled once (not investigated) |
| Phone → Mac, **no Wi-Fi** (GO mode, ch149) | Works | 10 MB in 12 s incl. accept; data phase 1.27 MB/s |
| Mac → phone, no Wi-Fi (GO mode, ch44) | Works | 31.7 MB in 38 s (~0.83 MB/s) |
| Phone → Mac, no Wi-Fi, ch44 | Works | 10 MB in 22 s; RTT 300–440 ms |
| Front-end app | WIP | `airdrop/app/`: service, BLE advert, Owly wrapper; no Main/Share/Tile yet |
| ROM integration | Planned | hub airdrop/INCLUSION_PLAN.md (2026-12-05) |

Mac → phone on ch149 without Wi-Fi: not yet tested (needs a click on the Mac).

## 2. Where everything is

**Public (motorola-scout/android_scout_lineage_bringup, `main`)**: `airdrop/`
- `patches/wlan-core-gen4m/0001–0010` on base `3bb512f` (MMI-A171VCH.41-15 driver + 6.1.157 fix).
- `patches/owly/0001–0004` on upstream Owly.
- `phone/owly/`: `owly_ctl.sh` (the interface an app uses), `owly_up.sh`, `owly_recv.sh`, `radio.toml`,
  `drivers.toml`, `bus.conf`. `tools/awdl_probe.c`. `README.md` status + run instructions.

**Private local trees**
- Driver: `~/Projects/scout_dump/airdrop/wlan-core-gen4m`, branch `scout-awdl-standalone`
  (`8509f44` = patch 0010, `4c4d134` = 0009, `efa8152` = 0008 …).
  Build: `cd ~/Projects/scout_dump/airdrop && bash build/build_wlan_local.sh`, output
  `lb/vendor/mediatek/kernel_modules/connectivity/wlan/core/gen4m/wlan_drv_gen4m_6878.ko`, then
  `$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-strip --strip-debug -o build/wlan_awdlN.ko <ko>`
  (NDK = `~/Android/Sdk/ndk/30.0.16248370`). Check `modinfo -F vermagic` = 6.1.157, this_module 0x440.
- Owly: `~/Projects/scout_dump/airdrop/ext/owly`, branch `scout-android` (`457ebc1` = pacing, patch 0004).
  Build: `PATH=~/.cargo/bin:$PATH`, `CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER=$B/aarch64-linux-android30-clang`
  `CC_aarch64_linux_android=` same, `AR_aarch64_linux_android=$B/llvm-ar`,
  `cargo build --release --target aarch64-linux-android -p owly-cli -p owlyd`. Host tests:
  `cargo test -p owly-awdl -p owly-radio --lib`.
- Snapshot: `~/Projects/scout_dump/milestone_20261204_airdrop/` (`bin/` + `MD5SUMS`, `phone_config/` incl.
  the test scripts, bring-up `README.md`).

**Driver builds** (`build/wlan_awdlN.ko`)

| ko | Contents | Use |
|---|---|---|
| awdl7 | 0001–0002 (speed fix) | conservative fallback, connected only |
| awdl12 | 0001–0008 | connected-mode reference |
| awdl17 | + 0009 | first no-Wi-Fi success |
| awdl18 | + RX peer registration | reliable no-Wi-Fi discovery |
| **awdl19** | + TX status totals, bit6 option (= 0010) | **current, loaded on the phone** (hot-swapped: a reboot returns to stock) |

**Phone (`/data/local/tmp`)**: `owly`/`owlyd` (md5 793b772b…, the known-good 7047b3f build; `owly.new` =
pacing build), `owly.bak`, `awdl_probe`, `iw`, `swap.sh`, `rewake.sh`, `owly_ctl.sh`, `owly_up.sh`,
`go2.sh`, `sp.sh`, `ab.sh`, `pace.sh`, `txs.sh`, `recv_test.sh`, test files `t20.bin` (md5 68ce7ae9…).
`/data/adb/owly`: `radio.toml`, `drivers.toml`, `bus.conf`, logs (`radio.log`, `owlyd.log`, `send.log`,
`recv.log`, `up.log`). Termux provides `dbus-daemon` (private bus at `/data/adb/owly/bus`).

## 3. Architecture

```
app/CLI ── owly_ctl.sh ── owly (CLI: browse/send/receive --json) ─┐
                                                                    ├─ D-Bus (private) ─ owlyd (AirDrop TLS/HTTP)
            owly radio up (AWDL node: sync, election, scheduling) ─┘
                 │ raw 802.11 via radiotap
            awdlmon0 (pseudo-monitor netdev made by the driver)  ←→ awdl0 (TAP, IPv6 link-local)
                 │
      MediaTek gen4m driver (patched) ── firmware ── air (ch44 shared / ch149 GO)
BLE advert app (local.ble.airdrop) ── makes the Mac open its AirDrop listener (awdl0 :8770)
```

- **Shared (connected) mode**: wlan0 associated with an AP; AWDL rides the AP's channel; p2p0 carries the AWDL
  MAC `2a:11:22:33:44:55` (its P2P-device BSS is the firmware's own MAC that ACKs). `awdl_probe ctl wlan0 FREQ 1`.
- **Standalone (no-Wi-Fi) mode**: wlan0 on but disconnected. `owly_up.sh` turns p2p0 into a P2P GO on the AWDL
  MAC (`iw dev p2p0 set type __p2pgo`, `iw dev p2p0 ap start DIRECT-aw 5745 20 100 2 head <beacon>`) giving an
  active BSS 1, then `awdl_probe ctl p2p0 5745 50`. Owly's `standalone_freq = 5745` (ch149).
- Vendor command 0xA0D2 (`awdl_ctl`): u32 freq + flags byte:
  - bit0: ROC keeper.
  - bit1: data on the ctl interface's own BSS (the GO).
  - bit2: action frames on the data queue.
  - bit3: AC_VO for no-STA_REC frames.
  - **bit4**: a STA_REC per peer on the GO.
  - **bit5**: multicast also as unicast to each peer.
  - bit6: persistent retry, which is worse.
  - **No-Wi-Fi = 50 (2|16|32).**
- Each `awdl_ctl` call prints and clears `awdl txs unicast/group: ok= life= rts= mpdu= …` (pr_info), and
  resets the driver's peer list.

## 4. Root causes found (no-Wi-Fi mode), in order

1. The AIS (station) BSS drops all TX when not connected; the P2P device BSS (idx 4) is refused by
   `kalHardStartXmit` (≥ MAX_BSSID_NUM). → use a P2P GO on p2p0 (BSS 1).
2. `kalGetEthDestAddr` read the "Ethernet DA" from 802.11 frames (garbage) → frames dropped as no STA_REC.
   Fixed for non-AIS BSSes (DA = A1).
3. **The firmware holds the GO's BMC WTBL entry while the GO has no clients.** Everything we sent stalled:
   the `kalPerMonUpdate` "Pending" count rose ~25/s, and no TX status ever came back. Fix: create a STA_REC (and
   WTBL) for each AWDL peer on the GO (`awdlOidAddPeer` via `kalIoctl`: `cnmStaRecAlloc(STA_TYPE_P2P_GC)`,
   OFDM rates, 11an, state 1 → 3). Unicast then goes out on its own WTBL and is ACKed.
4. With a WTBL, the HW header-translates the peer's frames to 802.3 and they went up `p2p0`, not `awdlmon0`.
   The RX hook now recognises Apple's SNAP (`aa aa 03 00 17 f2`) right after the 802.3 header and rebuilds
   the 802.11 data frame (`awdlMonRxEth`).
5. The GO's BMC queue only drains after its DTIM beacons, rarely while the Mac listens on our channel, so
   mDNS (multicast) never got through. Fix: send each multicast AWDL data frame also as unicast to each peer.
   (Owly has the same idea built in: `Config::unicast_groups`.)
6. Peers were only registered on our first unicast to them, and Owly sometimes sent none for >40 s, so
   discovery was flaky. Fix (0010): register the sender of any received Apple AWDL action frame at once
   (`awdlNotePeer` → work → `awdl_ensure_peer`).
7. GO mgmt frames passed with a channel went the P2P-device off-channel path and failed (status 3); with no
   channel they go on the GO's BSS.

## 5. Speed: what we measured and why

- 1500-byte frames, MCS7 SGI 20 MHz, no aggregation: ~360–540 µs of air each, so a theoretical ~2.7k frames/s
  if the peer were always on our channel. Measured on ch149 GO: 15,303 unicast frames in 16.5 s (~930/s).
- Loss: about 1.3% of unicast frames fail after the 30 HW retries (`mpdu=197`). That matches the TCP
  retransmits (~190 per 20 MB), and each one halves CUBIC's cwnd (it sat at ~29 with RTT 15–35 ms).
- Why the losses happen: Owly only starts unicast in shared slots (64 TU ≈ 65.5 ms each, 3 TU guard), but
  it hands the driver bursts of up to 64 frames (~30 ms of air). The radio sends them as fast as it can, so
  a burst started late in a slot runs past the slot's end, while the Mac is on another channel.
- Tried: bit6 (retry for up to 200 ms, no count limit) → 0.91 MB/s, 481 retransmits. Worse, because it
  blocks the queue. Kept off.
- The kernel has only reno and cubic, no BBR.
- **Next experiment, ready to run (Owly patch 0004, `owly.new` on the phone):** in `radio.toml`, set
  `tx_air_ahead_us = 4000` (and optionally `tx_air_overhead_us = 300`). This keeps only about 4 ms of frames in
  the radio and none that would finish after the shared run ends. Script: `sh pace.sh 0|4000|8000`.
  The first attempt was blocked by the session-level issue in §7, so it is not yet measured.
- Bigger levers, in order of payoff:
  1. **A-MPDU to the Mac.** We send with `MSDU_OPT_NO_AGGREGATE` on non-QoS data. Apple AWDL does Block Ack
     (Owly already accepts the Mac's ADDBA: `accept_addba`). For our direction we'd need QoS data frames plus
     a BA session for the peer's STA_REC. That could multiply throughput.
  2. **80 MHz on 149.** The Mac's AWDL runs 149/80 MHz. Start the GO at 80 MHz
     (`iw … ap start DIRECT-aw 5745 80 5775 100 2 …`) and use VHT rates. About 1.5–2× per frame.
  3. Better slot overlap: in connected mode the Mac gives its infra channel (44) about 8/16 slots during a
     transfer. In GO mode we could follow the Mac's busiest channel instead of a fixed 149.

## 6. Test procedures (all as root on the phone)

- **Hot-swap the driver** (allowed on the running phone; 7 swaps in one boot without a panic):
  `owly_ctl.sh stop`, then `cmd wifi stop-restricting-auto-join-to-subscription-id 1`, then push the ko,
  check its md5, `sync`, and run `setsid sh swap.sh /data/local/tmp/wlan_awdlN.ko &`. Poll `swap.log` for `done`.
  - If Wi-Fi doesn't come back ("WMT turn on WIFI fail", pre-cal status 0), run `setsid sh rewake.sh &`.
    It does BT+Wi-Fi off, `ctl.restart wlan_assistant`, screen sleep/wake, then Wi-Fi on.
  - After any swap or BT toggle, run `am force-stop local.ble.airdrop; am start -n local.ble.airdrop/.MainActivity`.
- **No-Wi-Fi run:** `sh go2.sh 5745 50`. It stops Owly, pauses Wi-Fi auto-join, starts the GO plus Owly, browses
  15 s, and prints TX statuses.
  - Then use `owly_ctl.sh send <mac> <file>`, or `sh sp.sh FILE` (send with TCP sampling; prints the
    data-phase MB/s).
  - `sh ab.sh FLAGS` re-flags, sends 20 MB and prints the totals.
- **Back to normal:** `owly_ctl.sh stop; cmd wifi stop-restricting-auto-join-to-subscription-id 1;`
  `svc wifi disable; svc wifi enable`.
- **Receive:** `setsid sh recv_test.sh &` (auto-accepts, logs to `recv.json`). A person picks "Scout" in the
  Mac's Share → AirDrop; ssh can't open the sheet ("Could not switch to audit session").
- **Proof a file really arrived:** send a fresh `/dev/urandom` file. AirDrop keeps the sender's mtime and
  birth time, so old copies on the Mac look new.

## 7. Diagnostics and gotchas

- **Mac side:**
  - Is the phone an AWDL peer? `ndp -an | grep 2a:11` (`permanent R` = yes).
  - Data plane: `ping6 fe80::2811:22ff:fe33:4455%awdl0`.
  - Is the AirDrop listener up? `netstat -an | grep 8770.*LISTEN`.
  - Capture: `sudo tcpdump -i awdl0`.
  - `tcpdump -I` monitor mode captures nothing on macOS 27; there's no air sniffer.
- **When the Mac has no :8770 listener, browse finds nothing** even though the radio is fine. Seen
  2026-12-05 with the Mac awake and set to Everyone; cycling the phone's Bluetooth (`svc bluetooth
  disable/enable`) and restarting the advert app brought the listener up in about 4 s. A dead advert
  also makes the Mac send RST on :8770.
- **Late on 12-05 (open):** after the BT cycle, the Mac's frames reached `awdlmon0` but Owly delivered
  nothing to awdl0 (rx 0), and pings from the Mac failed. With the old Owly binary, ping worked again but at
  RTT ~320 ms on 149 (earlier 30–130 ms). Browse still failed. The Mac's infra is ch44 80 MHz. Suspects: the
  Mac's AWDL schedule shifted (Owly's view of the peer's sequence), or stale state after many restarts.
  **First thing tomorrow:** fresh start (reboot the phone → swap awdl19 → advert), re-run `go2.sh 5745 50`, then
  `pace.sh`.
- dmesg is flooded by MTK `nic_txd_v2_compose (TX INFO)` lines, so it rotates within seconds. Read live with
  `timeout N cat /proc/kmsg | grep awdl` started *before* the action.
- `pkill -f <script name>` from inside `su -c "…<script name>…"` kills its own shell (exit 143, or silence).
  Use PID files.
- `cmd wifi start-restricting-auto-join-to-subscription-id 1` must run as root. Undo it with stop-…, then Wi-Fi
  off/on.
- The Mac stops answering when it's locked or asleep; AirDrop needs to be on "Everyone".
- Android sends its own IPv6 (MLD, mDNS for "Android.local") out of p2p0 while it is a GO. It's harmless but
  wastes air.
- The REQ/TX INFO DBGLOGs are filtered at runtime; use `pr_info` for anything you need to see.

## 8. Google's Pixel 10 approach (for comparison)

`mosey_server` (closed Rust, vendor partition, binder service) is the AWDL + AirDrop engine. Broadcom
"wondertap" gives a real monitor/injection interface `wonder0`, driven by private `ART_*` ioctls (set
channel 149/80, rate, BSSID). It runs AWDL on ch149 and reportedly takes the radio while AirDrop is
active, with no per-slot hopping. That is the same trade-off as our GO mode on 149.

## 9. Next steps (agreed order)

1. **Speed (in progress):** measure pacing (`pace.sh`). Then 80 MHz GO on 149. Then A-MPDU/BA towards the
   Mac. Also test Mac → phone on 149 without Wi-Fi.
2. Large-transfer stall (372 MB Mac → phone, no failure event).
3. App: MainActivity, ShareActivity (SEND/SEND_MULTIPLE picker → `owly_ctl.sh send`), ReceiveTile (QS tile →
   `receive`, accept prompt from the JSON `request` event), build script. JSON contract: browse
   `found{id,name,addr}`/`done`; send `asking`/`accepted`/`progress{sent,total}`/`result{result,reason}`
   (exit 0/1/2); receive `ready`/`request{from,model,offer}` (reply `accept` on stdin within 14 s)/`accepted`/
   `declined`/`withdrawn`/`urls`/`received{paths}`/`failed{reason}`.
4. ROM integration:
   - Driver into vendor_dlkm (prebuilt erofs + AVB footer, `modules.load`).
   - Daemon without D-Bus (`/dev/socket/airdrop`) with an init rc and sepolicy.
   - Platform-signed priv-app as the share sheet's Nearby component (`config_defaultNearbySharingComponent`;
     currently GMS Quick Share), forwarding Android targets to Quick Share.
   - Verify A17's IntentResolver honours it.
   - Auto-pick the mode: flags 1 when Wi-Fi is connected, GO + 50 on 149 when not.

## 10. Rules we work by

- Never put images, blobs, keys, logs or personal data in public repos. Format patches with
  `-- . ':!.*.cmd' ':!*.mod' ':!*.order'`, because build artifacts once slipped into 0009; it was fixed on 12-05.
- Commit identity: Bhupendra Sharma <BhupendraSharma-eng@users.noreply.github.com>.
- Don't push unless asked. Sync and check the md5 before any reboot or swap.
- The AWS build server stays stopped unless needed. Only touch resources tagged Project=project-parsing.

## 2026-12-05 pacing results (GO ch149, flags 50, awdl19, owly 457ebc1, 20.9 MB phone → Mac)
| tx_air_ahead_us | data phase | TCP retrans | unicast MPDU errors / ok |
|---|---|---|---|
| 0 (off) | 1.06 MB/s | 207 | n/a |
| 4000 | 0.94 MB/s | 267 | 184 (+86 flush) / 15310 |
| 8000 | 1.21 MB/s | 190 | 197 / 15297 |
Pacing does not move the ~1.3 % MPDU-error rate, and throughput stays within noise of the 1.27 MB/s baseline.
The losses are not from overrunning the slot. Pacing left off in radio.toml. Next levers: A-MPDU/BA towards the Mac,
80 MHz GO, and tracking when the Mac is actually on 149 (errors are retry-exhaustion = peer away).
Gotchas: the Mac rotates its AWDL MAC (sp.sh now takes it from go_browse.out). The Mac's :8770 listener expires after
a few minutes (cycle phone BT + restart advert). An Accept prompt not clicked within 20 s = "declined".

## 2026-12-05 ROOT CAUSE of phone→Mac losses: the Mac's own Wi-Fi association
Same setup (GO ch149, flags 50, pacing off), Mac disconnected from home Wi-Fi (it was on AP ch44/80 MHz):
20.9 MB data phase in 11.0 s = **1.90 MB/s** (vs 1.06–1.27), TCP retrans 19 (vs ~200), MPDU errors 19/15293 = 0.12 %
(vs ~1.3 %). The losses were frames sent while the Mac was away on its AP channel. Next: follow the peer's AWDL
schedule (send only in its 149 availability windows), or put the GO on the Mac's AP channel when it has one.
