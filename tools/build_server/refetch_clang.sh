#!/bin/bash
set -euo pipefail
sudo touch /var/lib/scout-keepalive
cd ~/android/lineage
rm -rf .repo/project-objects/platform/prebuilts/clang/host/linux-x86.git .repo/projects/prebuilts/clang/host/linux-x86.git prebuilts/clang/host/linux-x86
echo "$(date -u +%FT%TZ) clang: shallow refetch started" >> ~/scout_build/STATUS
for a in 1 2 3 4 5; do
    repo sync -c -j1 --no-tags --optimized-fetch prebuilts/clang/host/linux-x86 && break
    echo "$(date -u +%FT%TZ) clang attempt $a failed" >> ~/scout_build/STATUS; sleep $((a*300))
done
echo "$(date -u +%FT%TZ) clang: done ($(du -sh .repo/project-objects/platform/prebuilts/clang/host/linux-x86.git | cut -f1))" >> ~/scout_build/STATUS
# resume full pipeline (already-synced projects are skipped quickly)
exec bash ~/scout_build/server_fetch_all.sh
