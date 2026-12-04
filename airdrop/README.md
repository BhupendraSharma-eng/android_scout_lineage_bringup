# AWDL / AirDrop on scout (MediaTek gen4m Wi-Fi)

This is experimental work to bring up Apple Wireless Direct Link (AWDL) on the Moto Edge 60 Fusion. The
goal is AirDrop with Macs and iPhones, using [owl](https://github.com/seemoo-lab/owl) for AWDL and
[opendrop](https://github.com/seemoo-lab/opendrop) for AirDrop. The idea came from
[qualcomm-airdrop](https://github.com/Th0rgal/qualcomm-airdrop), but the MTK chip needs a different approach.

**Status:**

- **Working:** the phone joins a Mac's AWDL cluster while wlan0 stays connected to the AP:
  - owl syncs to the Mac.
  - The Mac lists the phone as an awdl0 neighbour.
  - IPv6 over awdl0 works (ping6 phone → Mac).
- **Still in progress:**
  - opendrop on top.
  - BLE AirDrop advertisement.
  - Channel stability.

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
- `patches/owl/`: the Android port of owl.
- `build/`:
  - `build_wlan.sh`: out-of-tree build of `wlan_drv_gen4m_6878.ko`.
  - `devcfg.vars`, `devcfg.cflags`: the device Kconfig, passed on the command line.
  - `gen_symvers.py`: rebuilds a `Module.symvers` from the phone's own modules' `__versions`. This is
    how we get the GKI CRCs; all of them match the shipped module.
- `tools/`:
  - `build_tools.sh`: static NDK builds of `iw`, `awdl_probe` and `owl`, with libnl, libpcap and libev.
  - `awdl_probe.c`: nl80211 and vendor-command probe tool (`tx`, `rawtx`, `rx`, `roc`, `ctl`, `monrx`, `montx`).
- `phone/`:
  - `swap.sh`: reloads the Wi-Fi driver in place.
  - `awdl_up.sh`: brings up AWDL and starts owl.

## Running it

1. Build the driver with `build/build_wlan.sh` and the tools with `tools/build_tools.sh`.
2. Before loading, check the module: `.gnu.linkonce.this_module` must be `0x440` bytes, the same as the
   shipped module. This needs `DEBUG_INFO_BTF` kept on. A size mismatch panics in `mod_sysfs_setup`.
3. Push the module and tools to `/data/local/tmp`. Run `sync`, then compare md5 sums: a reboot right
   after a push has corrupted a module.
4. Over **USB** adb, as root, run `sh swap.sh /data/local/tmp/wlan_awdl.ko`. Wi-Fi adb drops during the swap.
5. Run `sh awdl_up.sh [awdl-mac] [channel]`. The defaults are a locally administered MAC and channel 149.
   You should get an `awdl0` interface with a link-local IPv6 address.
6. Run opendrop on `awdl0`, for example in Termux.

Swapping the driver has quirks:

- **Do only one swap per boot.** Repeated `rmmod`/`insmod` of the driver ended in a DEVAPC violation
  panic after about five swaps. A reboot restores the stock driver.
- conninfra only re-runs Wi-Fi pre-calibration on screen-on, and only when both BT and Wi-Fi are off.
  `swap.sh` handles both conditions.
- `setprop ctl.restart wlan_assistant` replays NVRAM, so the new module registers its chrdev and
  conninfra callbacks.

## Known limits

- The remain-on-channel keeper competes with wlan0's own channel. AWDL and the AP sharing a channel
  behaves best.
- The A3/BSSID filter on RX data is the fixed AWDL BSSID `00:25:00:ff:94:73`.
- Android policy routing has no route for `awdl0`. `awdl_up.sh` adds table 97 and rules for it.
