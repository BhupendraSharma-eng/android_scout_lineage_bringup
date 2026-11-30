# LineageOS 24.0 (Android 17) for the Motorola Edge 60 Fusion (`scout`)

Unofficial build · 2026-11-29 · SELinux enforcing · signed with release keys

> **Warning:** Installing a custom ROM erases all data on the phone and needs an unlocked bootloader.
> Unlocking can void your warranty. You do this at your own risk. Read the whole guide before you start.

---

## 1. Which file do I download?

There are two builds. Pick **one**:

| Variant | File | Size | What's inside |
|---|---|---|---|
| **GApps** | `lineage-24.0-20261129-UNOFFICIAL-scout-gapps.zip` | 2.4 GB | LineageOS plus a lean Google set: Play Store, Play Services, Google Setup Wizard, backup/restore, contacts/calendar sync and the Gboard libraries. No Google Assistant, Feedback, Wellbeing, Android Auto stub, TalkBack or Markup. |
| **Vanilla** | `lineage-24.0-20261129-UNOFFICIAL-scout-vanilla.zip` | 2.2 GB | Pure LineageOS, with no Google apps. |

- Google apps are **already built into** the GApps zip. Don't flash a separate GApps package on top of either build.
- To switch between the variants later, you need a clean install (section 4.5).

Each variant also comes with five fastboot images: `boot.img`, `init_boot.img`, `vendor_boot.img`, `dtbo.img` and `vbmeta.img`. You need the images from the **same variant folder** as your zip, and you need them only for the first install.

**Checksums (SHA-256):**

```
8c3324f51f62049011d604eb8c756ee9bc8900e90eb085797193cd4b544268f5  lineage-24.0-20261129-UNOFFICIAL-scout-gapps.zip
6931166cb7ecb24904849a5b809a1214d3f2eee1989544bde35a4cd2d3066363  lineage-24.0-20261129-UNOFFICIAL-scout-vanilla.zip
```

Each folder has a `SHA256SUMS` file covering every file in it. Check your downloads with:

```
sha256sum -c SHA256SUMS
```

---

## 2. What works

- **Display:** 120 Hz with automatic refresh rate (drops to 60 Hz when idle) and blur effects.
- **Fingerprint:** the under-display sensor works, including unlocking with the **screen off**.
- **Calls and data:** mobile data and calls (tested on Jio), Wi-Fi and Bluetooth.
- **Audio:**
  - Dolby Atmos with its profiles, including the Dolby app.
  - LHDC over Bluetooth (tested with Moto Buds+).
  - Wired USB-C audio.
- **Camera:**
  - The stock **Moto Camera** with the Motorola photo engine: HDR photos and video.
  - The Aperture camera with access to every lens.
- **Video:** hardware VP9, HEVC and H.264 decoding.
- **Battery:** charging control, including charge limit and bypass charging.
- **Security:** SELinux enforcing, release-key signed and verified boot.
- **Updates:** future builds install as A/B (seamless) updates.
- **Performance:** zram with zstd compression and tuned read-ahead.

## 3. Known issues

- **Bluetooth head tracking** (spatial audio that follows your head, e.g. on Moto Buds+) isn't available. Spatial audio itself works.
- **AV1 video** is decoded in software and only up to 1080p. This chip has no AV1 hardware decoder, and stock behaves the same. YouTube clients fall back to hardware VP9, which handles 1440p and 4K fine.
- Bluetooth audio is encoded in software, because MediaTek's hardware offload path produces no sound. All codecs work.
- This build was tested on **XT2503-2 (India, dual SIM, no NFC)**. Other variants should boot, but NFC and region-specific features are untested.
- The kernel is Motorola's stock prebuilt kernel (from firmware A171VCH.41-15).

---

## 4. Installation

### 4.1 What you need

- A computer with the latest Android platform tools (`adb` and `fastboot`).
  - Download them from <https://developer.android.com/tools/releases/platform-tools>.
  - On Windows, also install the Motorola USB drivers.
- A good USB-C data cable.
- At least 60% battery.
- A **backup** of everything on the phone. Installing erases internal storage.

### 4.2 Unlock the bootloader (one time)

1. On the phone, open **Settings › About phone** and tap **Build number** seven times to enable Developer options.
2. In **Settings › System › Developer options**, turn on **OEM unlocking** and **USB debugging**.
3. Reboot to the bootloader:
   ```
   adb reboot bootloader
   ```
4. Get your unlock data and request a code from Motorola's official unlock page (<https://en-us.support.motorola.com/app/standalone/bootloader/unlock-your-device-a>):
   ```
   fastboot oem get_unlock_data
   ```
5. Unlock with the code Motorola sends you. The phone erases itself here.
   ```
   fastboot oem unlock <UNLOCK_CODE>
   ```

### 4.3 Put the phone on the right stock firmware

The ROM is built for, and tested only on, the stock **Android 17 firmware A171VCH.41-15** (`XT2503-2_SCOUT_RETIN_17_A171VCH.41-15`). Its vendor blobs come from that exact release, so the firmware underneath (modem, TEE, bootloader and the other firmware partitions) must match it. Other versions are untested: older firmware is not supported, and a newer stock update may work but can break the modem or other hardware until the ROM is rebuilt with matching blobs.

1. Check your version in **Settings › About phone › Android version › Build number**.
2. If you're on an older build, update with the stock system updater, or flash the full stock package first. The **Software Fix** option in Motorola's *Rescue and Smart Assistant* tool does this.

**Make both slots match.** This phone has two copies of the firmware, slot A and slot B, and LineageOS installs to the slot you're **not** currently using. That other slot has to carry the same firmware. From the unpacked stock firmware folder (the one containing `flashfile.xml`), with the phone in fastboot mode, run:

```bash
for p in apusys ccu connsys_bt connsys_gnss connsys_wifi dpm gpueb gz lk mcf_ota mcupm \
         modem pi_img scp spmfw sspm tee vcp; do
  fastboot flash ${p}_a $p.img
  fastboot flash ${p}_b $p.img
done
```

On Windows PowerShell, use the same partition list with a `foreach` loop. Only these firmware partitions are written.

> **Never** flash or erase any of these: `preloader`, `efuse`, `gpt`, `nvdata`, `nvram`, `protect1`, `protect2`, `persist`, `seccfg` or `frp`. They hold your IMEI and calibration data.

### 4.4 Install LineageOS

1. Boot the phone into fastboot mode. Either run `adb reboot bootloader`, or hold **Volume Down + Power** with the phone off.
2. From the variant folder you downloaded, flash the five images:
   ```
   fastboot flash boot boot.img
   fastboot flash init_boot init_boot.img
   fastboot flash vendor_boot vendor_boot.img
   fastboot flash dtbo dtbo.img
   fastboot flash vbmeta vbmeta.img
   ```
3. Boot into the new LineageOS Recovery:
   - Use the Volume keys to select **Recovery mode** in the bootloader menu, then press **Power**.
   - Or, from the computer, run `fastboot reboot recovery`.
4. In recovery, tap **Factory reset › Format data / factory reset** and confirm. This removes encryption and all data.
5. Go back, tap **Apply update › Apply from ADB**, then on the computer run the line for your variant:
   ```
   adb sideload lineage-24.0-20261129-UNOFFICIAL-scout-gapps.zip
   adb sideload lineage-24.0-20261129-UNOFFICIAL-scout-vanilla.zip
   ```
   - The computer may stop at about 47% and print `Total xfer: 1.00x`. That's normal.
   - Wait until the phone says the install completed ("Step 2/2" / "Install completed with status 0").
   - If recovery asks **"To install additional packages, you need to reboot recovery first. Do you want to reboot to recovery now?"**, tap **No**. Google apps are already built into the GApps zip, and nothing else needs flashing.
6. Tap **Reboot system now**. The first boot takes 3–5 minutes.

### 4.5 Updating to a newer build (keeps your data)

1. Download the newer zip of the **same variant**.
2. Reboot to recovery:
   ```
   adb reboot recovery
   ```
3. Tap **Apply update › Apply from ADB**, then sideload the new zip:
   ```
   adb sideload <new-zip>
   ```
4. Tap **Reboot system now**.

There's no need to flash the fastboot images or format data for an update.

To **switch variants** (GApps ↔ vanilla), repeat section 4.4 including **Format data**. Switching without wiping leaves broken app data behind.

### 4.6 Going back to stock

1. Flash the full stock firmware package. Use Motorola *Rescue and Smart Assistant › Software Fix*, or follow the `flashfile.xml` steps in the stock package with `fastboot`.
2. Relock the bootloader **only** after a complete, successful stock flash. Relocking with anything else installed bricks the phone.

---

## 5. Tips and troubleshooting

- **The phone boots back into recovery or the bootloader:** the firmware on the two slots doesn't match. Redo the slot-matching step in 4.3, then reinstall (4.4).
- **No mobile signal after installing:** the phone is probably on firmware other than A171VCH.41-15, or the two slots don't match. Flash the A171VCH.41-15 firmware to both slots (4.3) and reinstall.
- **`adb sideload` says "no devices" or "unauthorized":** make sure recovery is showing **Apply from ADB**. On Windows, reinstall the USB drivers.
- **The recovery shows a signature warning:** this happens if you're coming from another custom recovery. Choose **Yes** to continue. The zip is signed with this project's own release keys.
- **Root:** not included. Magisk or KernelSU (LKM mode, by patching `init_boot.img`) can be added after installation; you do this at your own risk.
- **Reporting bugs:** say which variant you have, your phone model (e.g. XT2503-2) and your firmware version. Attach the output of:
  ```
  adb logcat -b all -d > logcat.txt
  adb shell dmesg > dmesg.txt
  ```
  `adb shell dmesg` needs **Settings › System › Developer options › Rooted debugging** turned on.

---

## 6. Source code

- Device tree, patches and build tooling (branch `main`): <https://github.com/motorola-scout/android_scout_lineage_bringup>
- LineageOS: <https://github.com/LineageOS>
- MindTheGapps (Google apps), Android 17 branch: <https://gitlab.com/MindTheGapps>

The build applies small patches to `frameworks/base`, `frameworks/av` and Launcher3 (in `patches/`) for:

- the fingerprint sensor
- the Moto display panel
- Dolby
- Bluetooth spatial audio handoff
- launcher settings scrolling

## Credits

- The LineageOS team and the maintainers of the Motorola MediaTek trees (`lyriq`, `hardware/motorola`, `hardware/mediatek`, `device/mediatek/sepolicy_vndr`)
- MindTheGapps
- Motorola, for the kernel source release

LineageOS is a free, community-built distribution. This build is unofficial and not endorsed by LineageOS, Motorola or Google.
