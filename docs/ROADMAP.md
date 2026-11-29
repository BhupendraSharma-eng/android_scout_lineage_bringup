# LineageOS 24 bring-up roadmap

## Status summary

**User-verified on the live build:** Android boots, Setup Wizard runs (finishing required adb), the display reaches 120 Hz, Android touch works, Wi-Fi connects, LTE/5G data and VoLTE work, Bluetooth pairs and plays audio through software A2DP, and USB adb works.

The live build still has a repeated touch boost crash and a power service that can saturate a CPU core. Cold-boot IMS needs verification on the image with the fix built in.

**Effort:** S = small change or focused diagnosis, M = integration and regression testing, L = cross-layer or release work. Open items await implementation or diagnosis. In-progress items have a patch or draft awaiting integration or hardware verification. Done items are implemented and may still have a regression check listed.

## Tier 0 — Stability and release gates

| Gap | Root cause or evidence | Planned fix and verification | Effort | Status |
| --- | --- | --- | --- | --- |
| `touch_boost` crash loop | Vendor perf library fails to load, followed by a likely null function call and repeated init restarts. | Disable autostart to stop the loop. If touch latency regresses, restore matching library dependencies and guard failed loads and symbol lookups. Confirm zero repeat crashes. | S | open |
| `mtkpower_applist` CPU spin | Samples show nearly one full core consumed continuously. The looping thread and trigger are unknown. | Capture thread stacks and syscall activity, check app-list configuration and dependencies, and gate the service if optional. Confirm near-zero idle CPU and functioning power hints and thermal behavior. | M | open |
| IMS cold boot | Startup receiver registration throws a security exception. Startup ANRs were observed during the crash storm. | Bake the queued receiver compatibility fix into the image before first IMS start. Verify registration, VoLTE and radio recovery across repeated cold boots. | M | in-progress |
| Setup Wizard completion and recovery touch | Setup finish needed adb and the provisioning failure is unresolved. Recovery lacks the touchscreen module stack at input initialization. | Fix the provisioning handoff. Integrate the queued recovery patch, stage matching stock modules in the recovery ramdisk and load them in dependency order. Test touch, keys, sideload and reboot across supported variants. | M | in-progress |
| SELinux enforcing and release boot | The development build is permissive, with unresolved policy labels and transitions and bring-up debug services enabled. | Merge the scoped policy draft, run neverallow and Treble checks, then boot enforcing. Verify HAL transitions and required access. Drop the boot logger and debug remount, use authenticated non-root adb, and validate release signing and AVB. | L | in-progress |
| Data and keys across updates | Encryption and KeyMint are present. Credential unlock, key continuity and attestation across an update remain unverified. | Check device-encrypted and credential-encrypted storage around first unlock, and test existing hardware-backed keys and attestation through reboot and a signed OTA using test data. | L | open |

## Tier 1 — Daily functionality

| Gap | Root cause or evidence | Planned fix and verification | Effort | Status |
| --- | --- | --- | --- | --- |
| Optical fingerprint (UDFPS) | Sensor and touch are detected, but local illumination and pointer delivery to Goodix remain unconfirmed. | Validate the target panel ABI and Goodix touch ownership. Hook the SystemUI touch lifecycle to request FOD via `IDisplayPanel.setMode(4)`, wait for the panel transition, then forward the real pointer. Restore normal mode on lift, cancel or screen-off. Verify enrollment and unlock. | L | open |
| Camera | Camera enumeration and basic opens work. Camera thermal-node reads face policy denials. | Scope thermal reads and test every camera for photos, video, focus, flash, stabilization, zoom and third-party calls under enforcing. | M | open |
| Sensors, proximity and autobrightness | Sensors enumerate, but event delivery, calibration and wake behavior need testing. Sensor IPC shows a policy denial and software autobrightness is disabled in the capture. | Resolve the service label or transition, validate physical and fused streams, and tune the lux curve after testing call blanking and brightness ramps. | M | open |
| GPS | GNSS HAL registers. Fix time, accuracy and navigation are unverified. | Measure cold and warm outdoor fixes, assisted GNSS, reacquisition and screen-off tracking. Correct vendor configuration if failures reproduce. | M | open |
| Dual SIM | Single-SIM service works and dual standby is advertised. Second-slot and dual-SIM operation are unverified. | Test each slot alone and both together for calls, SMS, IMS, data switching and radio recovery. Correct slot or carrier configuration for reproducible failures. | M | open |
| Audio routes and calibration | Basic speaker and telephony paths are visible. Calibration reads face policy denials, and several routes are unverified. | Restore scoped calibration access and test speaker, earpiece, call uplink/downlink, recorder and camera mics, USB-C and Bluetooth call audio. | M | open |
| USB modes | adb works, but gadget function application and host role are unverified. | Test file/photo transfer, tethering, OTG, charge-only and locked/unlocked reconnect. Correct gadget acknowledgments or role swaps if needed. | M | open |
| Charging and thermal | Health and thermal HALs report data. Battery sysfs reads face policy denials and charging limits and thermal trips are unverified. | Label Health reads, verify charging negotiation and charge limits, then test throttling and recovery under sustained load while preserving stock protection. | M | open |
| OTA | Updater is present. Signed payload installation and slot recovery are unverified. | Configure the signed update feed and test payload validation, inactive-slot switching, successful boot marking and failure recovery with data intact. | L | open |

## Tier 2 — Performance and battery

| Gap | Root cause or evidence | Planned fix and verification | Effort | Status |
| --- | --- | --- | --- | --- |
| Power profile | BatteryStats reports 2 mAh, pointing to an invalid effective power profile. | Correct battery capacity against the stock pack specification. Validate power coefficients and measure unplugged drain on Wi-Fi, cellular and airplane mode. | S | open |
| Frame misses and refresh policy | SurfaceFlinger reports missed deadlines and 60/90/120 Hz modes. Workload and pipeline attribution are incomplete. | After Tier 0 CPU fixes, trace scrolling, launch, video and unlock with FrameTimeline. Tune refresh switching or composition against measured misses. | M | open |
| Doze, suspend and wakeups | The charging capture showed pending `usb0` wakeups. Unplugged suspend behavior is unknown. | Measure overnight unplugged drain, suspend residency, idle progression and wake-source deltas. Trace USB wakeups if they persist after disconnect. | M | open |
| A2DP hardware offload | Hardware offload starts silent. The vendor provider, codec configuration and DSP route need tracing. | Keep software A2DP as the default until offload is audible and stable across playback, reconnect and route changes. | M | open |
| Dexopt and startup | Background profile compilation is configured. Repeatable boot and app-launch baselines are missing. | Measure clean and subsequent boots and cold/warm launches before and after idle dexopt. Tune prebuilt profiles or startup dependencies where measurements justify it. | M | open |

## Tier 3 — Polish and optional features

| Gap | Root cause or evidence | Planned fix and verification | Effort | Status |
| --- | --- | --- | --- | --- |
| Cutout, padding, back gesture and Smooth display | Overlay changes are complete per roadmap status. Fresh-image regression checks remain. | Verify clock and cutout clearance in portrait and landscape, padding at larger text sizes, back gestures from both edges and actual refresh changes with Smooth display. | S | done |
| Dolby Atmos and speaker tuning | DAX and UI integration is missing, and stock tuning and effect dependencies need reconciliation. | Restore matching licensed tuning and effects, bring up DMS and DAX under enforcing, then integrate the UI with its framework dependency. Verify one active effect and compare output against stock. | L | open |
| LHDC v5 | The native software encoder is in-tree. Effective enablement, negotiation and PCM routing remain unverified. | Enable the native encoder through the Bluetooth build and feature configuration. Verify codec selection and audible playback on a compatible headset through reconnect and fallback. | M | open |
| Brightness, HDR, AOD and LiveDisplay | HDR capabilities and LiveDisplay are exposed. Brightness response, color switching and panel doze behavior remain unverified. | Check dimming, outdoor brightness and HDR rendering. Verify LiveDisplay mode changes and measure panel idle power before enabling AOD or ambient pulses. | M | open |
| GPU scaling under blur (smooth 120 Hz with blur on) | With SurfaceFlinger blur on, launch, shade and recents animations jank and drop frames. With blur off they hold 120 FPS. At idle the GPU race-to-idles correctly (about 3 % active, max OPP only in bursts), so the suspect is ramp-up and frame-aware boosting: FPSGO/GED not seeing frames from the Lineage framework, missing MTK frame or perf hints, or blur cost at 1220x2712. Blur is temporarily off in `vendor.prop` (`supports_background_blur=0`). | Capture Perfetto traces with GPU frequency and power, frame timeline and CPU frequency for app launch, shade and recents, blur on against blur off, and compare with stock. Check FPSGO/GED frame tracking, the touch and launch boost paths and GPU OPP floors during animations. Fix the policy or hints, then re-enable blur and verify no janky frames in `dumpsys gfxinfo` / FrameTimeline at 120 Hz. | L | open |
| RichTap haptics | Basic vibration works and RichTap requests appear in logs. Effect support is incomplete. | Map supported effects, tune intensity and use fallbacks for unsupported effects. Verify keyboard, navigation and notification feedback. | M | open |
| Moto Actions and Peek | Gesture and ambient display behavior lack end-to-end validation. | Verify the wake gestures and panel doze path, then integrate and test supported Moto Actions and Peek once suspend is stable. | L | open |

## User test checklist

- [ ] Record the build and install type. Cold-boot several times and check for touch boost restarts, sustained power-service CPU use and enforcing boot failures.
- [ ] On a test installation, finish Setup Wizard without adb. In recovery, test touch, hardware keys, sideload and reboot.
- [ ] Reconnect to Wi-Fi after suspend. Test LTE/5G data, VoLTE calls after cold boot, SMS, airplane-mode recovery, both SIM slots and data switching.
- [ ] Enroll a fingerprint, unlock after wake and cancel enrollment mid-touch. Confirm local illumination switches off after release or cancellation.
- [ ] On a test installation, apply a signed OTA and verify the new slot boots, credentials unlock, data is intact and previously created hardware-backed keys still work.
- [ ] Test all cameras, call proximity, autobrightness, rotation and outdoor GPS with the screen on and off.
- [ ] Check speaker, earpiece, microphones, USB-C and Bluetooth headset calls, plus software A2DP playback and reconnect. If exposed, test offload, LHDC, Dolby and haptic effects.
- [ ] Check adb, file and photo transfer, tethering, OTG and charge-only modes. Verify charging limits and thermal throttling and recovery.
- [ ] Check 60/90/120 Hz behavior, Smooth display, cutout and padding, and back gestures. If exposed, exercise HDR, LiveDisplay, AOD and Moto Actions or Peek.
- [ ] Leave the device unplugged overnight. Record battery drain, notification and alarm delivery, Doze progression and whether USB-related wakeups persist.
