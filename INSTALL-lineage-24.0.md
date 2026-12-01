# LineageOS 24.0 (Android 17) for the Motorola Edge 60 Fusion (`scout`)

Unofficial LineageOS 24.0 · GApps · Android user build · SELinux enforcing

> A first install requires an unlocked bootloader and erases all data on the phone.
> Unlocking can void your warranty. You do this at your own risk. Read the whole guide before you start.

---

## 1. Which file do I download?

Download the current GApps OTA zip and `SHA256SUMS` from the same release folder. This
release includes Google Play services, the Play Store and Setup Wizard. Additional
GApps packages are unnecessary. Existing Scout GApps users should follow section 4.5.
Switching from an older vanilla build to GApps requires a clean install.

For a first install, download `boot.img`, `init_boot.img`, `vendor_boot.img`, `dtbo.img`
and `vbmeta.img` from that same release folder. Check the downloaded files against
`SHA256SUMS` before installation. With all six files present, run:

```sh
sha256sum -c SHA256SUMS
```

---|---|---|---|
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
- **Security** uses enforcing SELinux, file-based encryption and project release-key signing for OTAs. The bootloader must remain unlocked (orange state). dm-verity is disabled in this release. Some apps may require a locked, certified device.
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
2. From the release folder you downloaded, flash the five images:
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
5. Go back, tap **Apply update › Apply from ADB**, then on the computer sideload the GApps OTA zip:
   ```
   adb sideload lineage-24.0-YYYYMMDD-UNOFFICIAL-scout.zip
   ```
   - The computer may stop at about 47% and print `Total xfer: 1.00x`. That's normal.
   - Wait until the phone says the install completed ("Step 2/2" / "Install completed with status 0").
   - If recovery asks **"To install additional packages, you need to reboot recovery first. Do you want to reboot to recovery now?"**, tap **No**. Google apps are already built into the GApps zip, and nothing else needs flashing.
6. Tap **Reboot system now**. The first boot takes 3–5 minutes.

### 4.5 Updating to a newer build (keeps your data)

Back up your data. On the previous Scout GApps build, open **Settings › System › Updater**,
refresh the list, download the newer signed GApps update and tap **Install**. Reboot when
Updater prompts you. Let the phone finish its first boot and the update finish merging
before making further boot changes. You can also import the signed zip using Updater’s
local update option. For an already-rooted phone, see section 5.1.

The migration from the 20261201 GApps userdebug build uses a full OTA and keeps data
after the project qualifies the update. Normal USB debugging still uses host authorization.
An existing authorized host may need to be authorized again. Android user builds run
ADB as the shell user and omit LineageOS Rooted debugging.

On the same Scout GApps release channel you can also sideload the signed zip from
Lineage Recovery via **Apply update › Apply from ADB**. Leave formatting and the
first-install fastboot images for clean installs.

### 4.6 Going back to stock

1. Flash the full stock firmware package. Use Motorola *Rescue and Smart Assistant › Software Fix*, or follow the `flashfile.xml` steps in the stock package with `fastboot`.
2. Relock the bootloader **only** after a complete, successful stock flash. Relocking with anything else installed bricks the phone.

---

## 5. Tips and troubleshooting

- **The phone boots back into recovery or the bootloader:** the firmware on the two slots doesn't match. Redo the slot-matching step in 4.3, then reinstall (4.4).
- **No mobile signal after installing:** the phone is probably on firmware other than A171VCH.41-15, or the two slots don't match. Flash the A171VCH.41-15 firmware to both slots (4.3) and reinstall.
- **`adb sideload` says "no devices" or "unauthorized":** make sure recovery is showing **Apply from ADB**. On Windows, reinstall the USB drivers.
- **Recovery signature warning** on an existing Scout GApps install means you should stop and check the OTA, release channel and recovery before proceeding.
- For a bug report, include your Scout model, firmware and LineageOS build. Capture `adb bugreport scout-bugreport.zip` from an authorized host and review it for personal information before sharing.

### 5.1 Optional KernelSU after a successful update

1. On the clean user build, check **Settings › About phone › Android version** and
   `adb shell uname -r`. This release uses Motorola’s kernel
   `6.1.157-android14-11-g14047afecd8b-ab16012876` (KMI `6.1-android14-11`).
   KernelSU calls the arm64 module family `android14-6.1`. Use the official Manager
   and the matching LKM from the same KernelSU release. If Manager reports the
   device unsupported or the kernel differs, stop and check compatibility.
   [KernelSU downloads](https://github.com/tiann/KernelSU/releases)
2. Download and checksum the **pristine LineageOS `init_boot.img` for the exact
   installed build** and save it on your computer for recovery. Copy it locally to the
   phone. In Manager choose **Install › Select a file**, choose that image and use
   LKM mode. Copy the resulting patched IMG back to the computer as
   `scout-init_boot-ksu.img`. Scout’s `boot.img` holds the kernel. Its generic
   ramdisk is in `init_boot.img`.
3. Record `adb shell getprop ro.boot.slot_suffix`, then use local USB to run
   `adb reboot bootloader` and `fastboot getvar current-slot`. Require the slot to
   match Android’s slot suffix (`_a` → `a`, `_b` → `b`). Flash the corresponding
   **one** partition, then reboot.
   ```sh
   # Slot a example. For slot b, use init_boot_b.
   fastboot flash init_boot_a scout-init_boot-ksu.img
   fastboot reboot
   ```
4. Verify Manager reports KernelSU installed in LKM mode. Test root only from an app
   you explicitly authorize. `adb shell id` should still report UID 2000 and
   `adb shell getenforce` should report `Enforcing`. For a boot failure, return to
   bootloader fastboot and flash the saved pristine image to the **same slot** using
   `fastboot flash init_boot_a init_boot.img` (use `init_boot_b` for slot b).
   Keep the bootloader unlocked and leave `boot`, `vendor_boot` and `vbmeta` alone.

A full OTA writes the new slot’s pristine `init_boot`. The recommended Scout path is
to boot the new build unrooted, let its merge finish, and repeat these steps with that
build’s pristine image. Use full OTAs for this workflow. An incremental OTA may reject
a patched source partition. Restoring the exact pristine source image before applying
an incremental OTA is required in that case. KernelSU Manager can install to the
inactive slot after Updater says **Reboot**, when the device is already rooted and the
target slot and KMI have been qualified. Scout’s inactive-slot path still needs testing.
[KernelSU installation and OTA guide](https://kernelsu.org/guide/installation.html)

---

## 6. Release announcement wording

LineageOS 24.0 for Scout is an unofficial Android user build. It uses project release-key
signing for OTAs, enforcing SELinux and file-based encryption. The bootloader stays
unlocked (orange state) and dm-verity is disabled. Users on the prior Scout GApps build
can use the full signed GApps update in Updater after qualification. Root is optional
after installation using KernelSU LKM on the matching release’s `init_boot.img`.

## 7. Source code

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
