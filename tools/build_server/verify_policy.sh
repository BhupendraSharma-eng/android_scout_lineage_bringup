#!/bin/bash
bash ~/scout_build/reextract.sh > ~/scout_build/conflicts.log 2>&1
grep -q "SOONG OK" ~/scout_build/conflicts.log || { echo "VERIFY FAILED"; exit 1; }
cd ~/android/lineage && export USE_CCACHE=1 CCACHE_EXEC=/usr/bin/ccache WITH_ADB_INSECURE=true && source build/envsetup.sh >/dev/null && breakfast scout >/dev/null 2>&1 && mka selinux_policy > ~/scout_build/sepolicy.log 2>&1 && echo "POLICY OK" || echo "POLICY FAILED"
