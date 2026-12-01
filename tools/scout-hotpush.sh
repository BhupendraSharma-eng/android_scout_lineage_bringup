#!/bin/bash
# Tier 1 fast loop: build Soong/Make modules on the build server, copy only their
# installed files to the phone over adb, then restart what needs restarting.
#
#   tools/scout-hotpush.sh [--restart none|framework|service:<name>|bluetooth|reboot] <module>...
#
# One-time phone setup (see tools/scout-hotpush-setup.sh): adb root, disable-verity,
# reboot, adb remount (writable overlayfs over system/vendor/product/system_ext).
# A full OTA restores the original partitions.
#
# Safety: if the phone does not reach sys.boot_completed within BOOT_TIMEOUT seconds
# after a framework restart or reboot, the script drops the whole remount overlay
# (adb enable-verity + reboot), which brings back the untouched installed build.
set -euo pipefail

SERVER=${SCOUT_SERVER:-scout-build}
TREE=${SCOUT_TREE:-android/lineage}
PRODUCT_OUT=out/target/product/scout
SERIAL=${ANDROID_SERIAL:-}
RESTART=none
BOOT_TIMEOUT=${BOOT_TIMEOUT:-240}

die() { echo "error: $*" >&2; exit 1; }
adbs() { adb ${SERIAL:+-s "$SERIAL"} "$@"; }

[ "${1:-}" = "--restart" ] && { RESTART=$2; shift 2; }
[ $# -ge 1 ] || die "usage: $0 [--restart none|framework|service:<name>|bluetooth|reboot] <module>..."
MODULES=("$@")

[[ "$(adbs shell getprop ro.build.type | tr -d '\r')" == userdebug ]] ||
  die "hot-push requires a userdebug Scout development build"

echo ">> building ${MODULES[*]} on $SERVER"
ssh "$SERVER" "cd ~/$TREE && export SCOUT_GAPPS=true BUILD_USERNAME=bhupendra BUILD_HOSTNAME=scout-build && \
  source build/envsetup.sh >/dev/null && breakfast scout userdebug >/dev/null && m ${MODULES[*]} 2>&1 | tail -3"

echo ">> resolving installed files"
FILES=$(ssh "$SERVER" "cd ~/$TREE && python3 - ${MODULES[*]} <<'PY'
import json, sys
info = json.load(open('out/target/product/scout/module-info.json'))
out = set()
def add(name):
    for key in (name, name + ':64'):
        for p in info.get(key, {}).get('installed', []):
            if p.startswith('out/target/product/scout/') and '/symbols/' not in p:
                out.add(p[len('out/target/product/scout/'):])
for m in sys.argv[1:]:
    add(m)
    # Also offer the module's direct shared-library dependencies; the push step
    # only copies those that are missing on the phone.
    for dep in info.get(m, {}).get('shared_libs', []) + info.get(m, {}).get('dependencies', []):
        if dep.endswith('-ndk') or dep.startswith(('vendor.', 'android.hardware.', 'lib')):
            add(dep)
print('\n'.join(sorted(out)))
PY")
[ -n "$FILES" ] || die "no installed files found for ${MODULES[*]}"
echo "$FILES" | sed 's/^/   /'

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
for f in $FILES; do
  mkdir -p "$STAGE/$(dirname "$f")"
  # Optional dependency libraries may not be built; skip them instead of failing.
  scp -q "$SERVER:$TREE/$PRODUCT_OUT/$f" "$STAGE/$f" 2>/dev/null || {
    echo "   (skipping unbuilt $f)"; FILES=$(printf '%s\n' $FILES | grep -vxF "$f"); }
done

echo ">> pushing"
PUSHED=()
adbs root >/dev/null; adbs wait-for-device
adbs remount >/dev/null 2>&1 || die "adb remount failed: run tools/scout-hotpush-setup.sh first"
for f in $FILES; do
  # Dependency libraries are only pushed when the phone does not have them yet.
  case "$f" in */lib64/*|*/lib/*)
    if adbs shell "[ -e /$f ]" && ! printf '%s\n' "${MODULES[@]}" | grep -qx "$(basename "${f%.so}")"; then
      continue
    fi ;;
  esac
  adbs push "$STAGE/$f" "/$f" >/dev/null || die "push failed: /$f"
  PUSHED+=("/$f")
done
# Relabel after everything (including any new *_file_contexts) is in place.
for f in "${PUSHED[@]}"; do
  adbs shell "restorecon $f" >/dev/null 2>&1 || die "restorecon failed: $f"
done
adbs shell sync

case "$RESTART" in
  none) ;;
  bluetooth) adbs shell 'cmd bluetooth_manager disable; sleep 3; cmd bluetooth_manager enable' ;;
  service:*) adbs shell "setprop ctl.restart ${RESTART#service:}" ;;
  framework|reboot)
    [ "$RESTART" = framework ] && adbs shell 'stop; start' || adbs reboot
    adbs wait-for-device
    for i in $(seq 1 $((BOOT_TIMEOUT / 5))); do
      [ "$(adbs shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break
      sleep 5
    done
    if [ "$(adbs shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" != 1 ]; then
      # Deleting files on the overlay would hide the originals too (whiteouts).
      # Drop the whole overlay instead: enable-verity discards it on reboot and
      # the untouched installed build boots again.
      echo "!! boot did not complete; dropping the remount overlay and rebooting" >&2
      adbs root >/dev/null; adbs wait-for-device
      adbs enable-verity || true
      adbs reboot
      die "rolled back: overlay dropped (re-run tools/scout-hotpush-setup.sh to resume hot-pushing)"
    fi
    adbs shell 'logcat -d -b crash | grep -c "FATAL EXCEPTION IN SYSTEM"' | sed 's/^/   system crashes: /'
    ;;
  *) die "unknown --restart $RESTART" ;;
esac
echo ">> done"
