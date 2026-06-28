#!/bin/bash
# soong_patch_loop.sh — Iteratively fix vendor_available Soong errors (external/ only)
set -euo pipefail
export PATH=~/bin:$PATH
L=~/android/lineage
LOG=~/scout_build/soong_patch_loop.log
MAX=15

patch_external_dep() {
    local dep="$1"
    find "$L/external" -name Android.bp -exec grep -l "name: \"${dep}\"" {} \; 2>/dev/null | while read -r f; do
        if grep -A5 "name: \"${dep}\"" "$f" | grep -q vendor_available; then return 0; fi
        if grep -A8 "name: \"${dep}\"" "$f" | grep -qE "vendor: true|proprietary: true"; then return 0; fi
        sed -i "/name: \"${dep}\",/a\\    vendor_available: true," "$f"
        echo "PATCHED $dep in $f" | tee -a "$LOG"
    done
}

remove_conflict() {
    local mod="$1" file="$2"
    [ -f "$file" ] || return
    python3 - "$file" "$mod" <<'PY'
import re, sys
path, mod = sys.argv[1], sys.argv[2]
text = open(path).read()
pat = rf'(cc_library[^\{{]*\{{[^}}]*name:\s*"{re.escape(mod)}"[^}}]*)\}}'
m = re.search(pat, text, re.DOTALL)
if not m: sys.exit(0)
block = m.group(0)
if "vendor_available: true" in block and re.search(r"vendor:\s*true", block):
    new_block = re.sub(r"\n\s*vendor_available:\s*true,", "", block, count=1)
    open(path, "w").write(text.replace(block, new_block, 1))
    print(f"REMOVED conflict vendor_available from {mod} in {path}")
PY
}

cd "$L"
source build/envsetup.sh >/dev/null 2>&1
lunch lineage_scout trunk_staging userdebug >/dev/null 2>&1

# Ensure base external chain
for pair in google-highway:libhwy skia:libskia_skcms XMP-Toolkit-SDK:xmp_toolkit_sdk XMP-Toolkit-SDK:zuid_md5; do
    dir="${pair%%:*}"; mod="${pair##*:}"
    f="$L/external/$dir/Android.bp"
    grep -A3 "name: \"${mod}\"" "$f" | grep -q vendor_available || sed -i "/name: \"${mod}\",/a\\    vendor_available: true," "$f"
done

for i in $(seq 1 $MAX); do
    echo "=== attempt $i ===" | tee -a "$LOG"
    rm -rf out/soong/.bootstrap
    if mka recoveryimage -j$(nproc) > ~/scout_build/recovery_build.log 2>&1; then
        echo "BUILD SUCCESS" | tee -a "$LOG"
        exit 0
    fi
    err=$(grep "^error:" ~/scout_build/recovery_build.log | head -1) || true
    echo "$err" | tee -a "$LOG"
    [ -z "$err" ] && exit 1

    if echo "$err" | grep -q "doesn't make sense at the same time"; then
        mod=$(echo "$err" | sed -n 's/.*module "\([^"]*\)".*/\1/p')
        file=$(echo "$err" | sed -n 's/error: \([^:]*\):.*/\1/p')
        remove_conflict "$mod" "$L/$file"
        continue
    fi

    if echo "$err" | grep -q "missing variant"; then
        dep=$(echo "$err" | sed -n 's/.*dependency "\([^"]*\)".*/\1/p')
        patch_external_dep "$dep"
        continue
    fi

    echo "Unhandled error, stopping." | tee -a "$LOG"
    tail -20 ~/scout_build/recovery_build.log
    exit 1
done
echo "Max iterations reached" | tee -a "$LOG"
exit 1
