#!/bin/bash
# extract-files.sh — Extract proprietary blobs from connected device or mounted vendor
set -e

DEVICE=scout
VENDOR=scout

# Helper from LineageOS extract-utils
if [ -f "${ANDROID_ROOT:-.}/vendor/lineage/build/tools/extract_utils.sh" ]; then
    . "${ANDROID_ROOT}/vendor/lineage/build/tools/extract_utils.sh"
elif [ -f "${ANDROID_ROOT:-.}/lineage-sdk/tools/extract_utils.sh" ]; then
    . "${ANDROID_ROOT}/lineage-sdk/tools/extract_utils.sh"
else
    echo "extract_utils.sh not found — run extract_blobs.sh instead for stock zip"
    exit 1
fi

./proprietary-files.txt
