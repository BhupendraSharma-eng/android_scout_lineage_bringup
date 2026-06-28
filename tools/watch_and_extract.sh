#!/bin/bash
# watch_and_extract.sh — Wait for firmware upload, then extract blobs + dtbo
set -e
ZIP="${HOME}/firmware_upload/SCOUT_G_SYS_W1VCS36H.14_20_19_4_subsidy_DEFAULT_regulatory_DEFAULT_cid50_CFC.xml.zip"
EXPECTED=6442450944  # 6.0 GiB
LOG="${HOME}/scout_build/extract_blobs.log"

echo "Waiting for firmware upload to complete..." | tee -a "$LOG"
while true; do
    if [ -f "$ZIP" ]; then
        SIZE=$(stat -c%s "$ZIP" 2>/dev/null || echo 0)
        echo "[$(date +%H:%M:%S)] Upload: $(( SIZE / 1024 / 1024 )) MB / $(( EXPECTED / 1024 / 1024 )) MB" | tee -a "$LOG"
        if [ "$SIZE" -ge "$EXPECTED" ]; then
            echo "Upload complete. Starting extraction..." | tee -a "$LOG"
            bash "${HOME}/scout_build/extract_blobs.sh" "$ZIP" 2>&1 | tee -a "$LOG"
            exit 0
        fi
    fi
    sleep 30
done
