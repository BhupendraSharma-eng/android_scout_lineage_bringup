#!/bin/bash
#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# Run ON THE BUILD SERVER. Fetches everything needed before the first build:
#   1. LineageOS 24.0 source + scout local manifest  -> ~/android/lineage
#   2. Device tree from the bring-up repo            -> device/motorola/scout
#   3. Prebuilts + stock dump uploaded by tools/upload_stock_to_server.sh
#      -> device/motorola/scout/prebuilts and vendor/motorola/scout (extract-files.py)
#
# Usage (in tmux):  bash server_fetch_all.sh 2>&1 | tee ~/scout_build/fetch.log
# Progress marker:  ~/scout_build/STATUS

set -euo pipefail

SRC=${SRC:-$HOME/android/lineage}
WORK=${WORK:-$HOME/scout_build}
BRANCH=${BRANCH:-lineage-24.0}
REPO_URL=${REPO_URL:-https://github.com/BhupendraSharma-eng/android_scout_lineage_bringup}
# AOSP (googlesource) throttles parallel fetches with RESOURCE_EXHAUSTED; keep this low.
JOBS=${JOBS:-4}

status() { echo "$(date -u +%FT%TZ) $*" | tee -a "$WORK/STATUS"; }

mkdir -p "$SRC" "$WORK"
# Keep the idle auto-stop away while this runs (removed on exit)
sudo touch /var/lib/scout-keepalive
trap 'sudo rm -f /var/lib/scout-keepalive' EXIT
trap 'status "FAILED at line $LINENO: $BASH_COMMAND"' ERR

# --- bring-up repo (device tree, manifest, tools) ---
if [ -d "$WORK/bringup/.git" ]; then
    git -C "$WORK/bringup" fetch -q origin "$BRANCH" && git -C "$WORK/bringup" checkout -q -B "$BRANCH" "origin/$BRANCH"
else
    git clone -q -b "$BRANCH" "$REPO_URL" "$WORK/bringup"
fi
status "bringup repo at $(git -C "$WORK/bringup" rev-parse --short HEAD)"

# --- LineageOS source ---
cd "$SRC"
if [ ! -d .repo ]; then
    repo init -u https://github.com/LineageOS/android.git -b "$BRANCH" --git-lfs --depth=1 --no-clone-bundle
fi
mkdir -p .repo/local_manifests
cp "$WORK/bringup/manifest/scout.xml" .repo/local_manifests/scout.xml

status "repo sync started (-j$JOBS)"
ok=0
for attempt in 1 2 3 4 5 6; do
    if repo sync -c -j"$JOBS" --no-tags --optimized-fetch --force-sync; then
        ok=1; break
    fi
    status "repo sync attempt $attempt failed, retrying"
    sleep $((attempt * 300))   # back off: quota resets over minutes
done
[ "$ok" = 1 ] || { status "repo sync FAILED"; exit 1; }
status "repo sync done ($(du -sh "$SRC" --exclude=.repo 2>/dev/null | cut -f1) checkout)"

# --- device tree ---
mkdir -p device/motorola/scout
rsync -a --delete --exclude 'prebuilts/' "$WORK/bringup/android_device_motorola_scout/" device/motorola/scout/
status "device tree installed"

# --- wait for the upload from the workbench PC ---
until [ -e "$WORK/upload/.complete" ]; do
    status "waiting for upload ($(du -sh "$WORK/upload" 2>/dev/null | cut -f1) so far)"
    sleep 300
done
mkdir -p device/motorola/scout/prebuilts
rsync -a --delete "$WORK/upload/prebuilts/" device/motorola/scout/prebuilts/
cp "$WORK/upload/modules.load.vendor_ramdisk" "$WORK/upload/modules.load.vendor_ramdisk_recovery" device/motorola/scout/
status "prebuilts installed ($(ls device/motorola/scout/prebuilts/modules/vendor_ramdisk | wc -l) modules)"

# --- blobs (extract-files.py rearranges its input, so use a throwaway copy) ---
rm -rf "$WORK/dump-work" && cp -a "$WORK/upload/dump" "$WORK/dump-work"
(cd device/motorola/scout && ./extract-files.py "$WORK/dump-work") > "$WORK/extract.log" 2>&1 \
    || { status "extract-files.py FAILED (see extract.log)"; exit 1; }
rm -rf "$WORK/dump-work"
status "blobs extracted: $(find vendor/motorola/scout/proprietary -type f | wc -l) files"

status "ALL DONE - ready for: source build/envsetup.sh && breakfast scout && mka bacon"
