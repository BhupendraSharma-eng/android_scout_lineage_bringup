# Bugs found while building the scout ROM

Every defect we hit and fixed while bringing up LineageOS 24.0 on scout (Motorola Edge 60 Fusion,
MT6878), with where it lives, the fix, and whether it belongs upstream. Patch paths are relative to
`patches/lineage-24.0/` in this repo; device tree commits are in
`motorola-scout/android_device_motorola_scout` (`lineage-24.0`).

**Upstream** column: `AOSP` = android-review.googlesource.com, `Lineage` = review.lineageos.org,
`GitHub` = the project's GitHub repo, `—` = specific to scout or Motorola's stock firmware, so not
upstreamable. See [UPSTREAMING.md](UPSTREAMING.md) for how the upstream ones are submitted.

## Platform bugs (generic, upstream candidates)

| # | Component | Symptom | Root cause / fix | Patch | Upstream |
|---|---|---|---|---|---|
| 1 | Launcher3 | Home settings list can't be scrolled fully | Preference container measured against row count, insets applied inside the coordinator; measure to the collapsed app-bar viewport and pad outside | `packages_apps_Launcher3/0001` | Lineage |
| 2 | hardware/mediatek USB gadget HAL | MTP/PTP/tethering never switch on | In configfs mode 1, init links functions as `f1, f2…`; `resetGadget()` only removed `function*` links, so relinking failed. Remove both | `hardware_mediatek/0001` | Lineage |
| 3 | hardware/mediatek USB gadget HAL | USB data dead after boot when the vendor sets `sys.usb.controller=none` temporarily | Controller name cached at HAL start; read it at use time | `hardware_mediatek/0002` | Lineage |
| 4 | hardware/google/pixel `MonitorFfs` | Same as 3 for the FFS monitor: writes the stale `none` to UDC, unbinding the gadget | Read the controller name at pull-up time | `hardware_google_pixel/0001` | Lineage (and AOSP) |
| 5 | hardware/motorola MotoActions | Chop-chop flashlight does nothing after boot | Rear-flash camera ID resolved in the constructor before the camera provider registers; rediscover on torch status/chop, drop cached ID when unavailable | `hardware_motorola/0001` | Lineage |
| 6 | lineage-sdk LiveDisplay | system_server can stall at boot completed on devices without the Anti-flicker HAL; setting lost after doze | Waiting `getService` lookup → non-waiting lookup; reapply saved state on display on | `lineage-sdk/0001` | Lineage (lookup part generic; reapply part arguably device-specific) |
| 7 | frameworks/base fingerprint | Optical UDFPS enrollment never captures on Goodix AIDL v3 HALs | HAL ignores the `*WithContext` pointer callbacks; opt-in prop `ro.vendor.fingerprint.legacy_pointer_events` uses the legacy ones | `frameworks_base/0003` | Lineage |
| 8 | frameworks/base vibrator | Wrong haptic amplitudes after a device fallback adaptation | Amplitudes resolved before fallback adaptation; resolve after (commit message needs writing before submission) | `frameworks_base/0006` | AOSP |
| 9 | Bluetooth HID host | Classic HID of a headset found by SDP after A2DP connected is never connected | Delayed connection pass already ran without HID policy; start HID Host when SDP first reveals HID on a bonded, connected A2DP peer | `packages_modules_Bluetooth/0001` | AOSP |
| 10 | AudioMixer | 5.1 bed into a 7.1/7.1.4 spatializer loses channel positions | Stereo downmix path used for strict upmixes; use the positional remixer (copy with silence in unoccupied positions) | `frameworks_av/0008` | AOSP |
| 11 | AudioPolicy | Spatializer output not found when the profile carries extra flags | `getSpatializerOutputProfile()` required flags == SPATIALIZER exactly; match the bit | `frameworks_av/0012` | AOSP |

## Device-quirk workarounds in platform code (not upstreamable as-is)

| # | Component | Symptom | Fix | Patch |
|---|---|---|---|---|
| 12 | Bluetooth HID | Moto Buds+ return no HID record to a Service Search | Retry once with a Search Attribute request | `packages_modules_Bluetooth/0002` |
| 13 | Bluetooth HID | Moto Buds+ omit HID even from the attribute search, then accept a later connect | One delayed HID connect after a completed SDP miss | `packages_modules_Bluetooth/0003` |
| 14 | SurfaceFlinger | AOD blank, 1 s CMDQ timeout (NT37706 video-mode panel) | DOZE then one frame then DOZE_SUSPEND, gated on MediaTek's `debug.sf.force_set_doze_before_suspend` | `frameworks_native/0001` |
| 15 | SurfaceFlinger | 60 Hz panel vs 120 Hz pacing (jank) after unlock from AOD | Hold mode changes while dozing (same gate) | `frameworks_native/0002` |
| 16 | AudioFlinger / AudioPolicy / CCodec | Dolby DAP, head tracking and spatializer interplay on A2DP and USB | Scout-specific wiring | `frameworks_av/0001`–`0007`, `0009`–`0011` |
| 17 | SystemUI / AudioService / PhoneWindowManager | Moto UDFPS illumination, double-tap wake, volume boost, AOD burn-in, camera policy at boot | Motorola feature support | `frameworks_base/0001`, `0002`, `0004`, `0005`, `0007`–`0014` |
| 18 | Bluetooth A2DP | LHDCv5 low-latency trial, software encoding for non-speakers | Experimental / device policy | `packages_modules_Bluetooth/0004`, `0005` |

## Device tree, sepolicy and build bugs (scout only)

Fixed in the device tree; listed so the reasons are not lost.

| # | Area | Symptom | Fix |
|---|---|---|---|
| 19 | Boot / USB | USB data dead after boot: Moto USB secure mode sets `sys.usb.controller=none` | Fixed at the HAL (3, 4); sysfs/configfs labels `2dd1d9a` |
| 20 | system_server | Crash from brightness config | `a196ef1` |
| 21 | AOD | Blank or wrong brightness, touch unavailable in AOD | `38df573`, `18f3013`, `40f2c8f`, `0812fc3` |
| 22 | Audio | MTK A2DP offload buffers, USB audio offload access, stock audio path props, Dolby state persistence | `eec7007`, `571eead`, `97384fe`, `a6de6cf`, `ea71ce8` |
| 23 | Camera | Moto camera props invisible to the camera app | `17d67d7`, `dc87fc2` |
| 24 | Power | Unattributed wakeups, PowerHAL tuning access | `7e6a060`, `264faa8`, `60c003e`, `f2e97d5` |
| 25 | LiveDisplay sepolicy | Policy compile order, panel HAL client access | `df6395e`, `e2bbe90` |
| 26 | Wi-Fi | SoftAP and radio stats policy lost vs stock | `0ff8cf0` |
| 27 | Build | Prebuilt vendor_dlkm without an AVB footer fails `make_vbmeta_image` ("does not look like a vbmeta image") | Add a hashtree footer with stock parameters (see `airdrop/BUILDING.md`) |

## Scout Drop bugs (our code)

| # | Component | Symptom | Fix | Where |
|---|---|---|---|---|
| 28 | scoutdropd | Auto mode picked GO (no-Wi-Fi) while connected | iw 6.x prints `freq: 5220.0`; parse as a float and require `Connected to` | owly `7dc582e` |
| 29 | scoutdropd | Route rules re-added (EEXIST) every 5 s | Android names table 97 `local_network` in `ip rule show`; match either | owly `7dc582e` |
| 30 | AWDL driver | Hooks stay active and `awdlmon0` remains after stop | `awdl_ctl` freq 0 + flags 0 = explicit off; monitor netdev removed from a work item | driver `fcd631b`, hub patch 0012 |
| 31 | scoutdropd | Receive fails with EROFS | Owly's identity lives in `$XDG_STATE_HOME`; HOME is `/` for root, unset for init; pin to the daemon state dir | owly `f9dd1fc` |
| 32 | scoutdropd | Failed receive leaves an empty inbox directory | open | — |
| 33 | scoutdropd | `.md` arrives as `application/octet-stream` | open (UTI → MIME table) | — |
| 34 | Scout Drop | Mac only listens after a BLE advert; advert dies on Bluetooth toggle | open: daemon should own the advert | — |
| 35 | ScoutDrop app | First 20261205 build boot-looped: system_server `IllegalStateException: Signature\|privileged permissions not in privileged permission allowlist ... SCHEDULE_EXACT_ALARM` | `prebuilt_etc` installed the permission files without `.xml` (needs `filename_from_src: true`), and the allowlist lacked `SCHEDULE_EXACT_ALARM` | app `fe050b9` |
| 36 | scoutdropd | ROM service crash-looped (`init.svc.scoutdropd=restarting`) | Defaults still pointed at the superseded vendor layout; system_ext defaults + explicit `--config/--override` in the rc | owly `ebaedc9`, device `ac469f0` |
