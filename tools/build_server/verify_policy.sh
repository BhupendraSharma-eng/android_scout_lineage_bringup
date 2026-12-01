#!/bin/bash
# Compile the assembled user system and recovery policy with neverallows enabled.
cd ~/android/lineage || exit 1
unset WITH_ADB_INSECURE SELINUX_IGNORE_NEVERALLOWS
export SCOUT_GAPPS=true
if source build/envsetup.sh >/dev/null && breakfast scout user &&
   [[ "$(get_build_var TARGET_BUILD_VARIANT)" == user ]] &&
   [[ "$(get_build_var SELINUX_IGNORE_NEVERALLOWS)" != true ]] &&
   mka selinux_policy sepolicy_neverallows sepolicy.recovery > ~/scout_build/sepolicy.log 2>&1; then
  echo "USER POLICY OK"
else
  echo "USER POLICY FAILED"
  exit 1
fi
