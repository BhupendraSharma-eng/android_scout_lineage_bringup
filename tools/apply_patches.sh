#!/bin/bash
# Apply the scout platform patches to a source tree that does not use the
# patched forks (e.g. another LineageOS-based ROM): tools/apply_patches.sh <tree>
set -e
here=$(cd "$(dirname "$0")/../patches/lineage-24.0" && pwd)
tree=${1:?usage: $0 <android source tree>}
for d in "$here"/*/; do
  proj=$(basename "$d"); path=${proj//_//}            # frameworks_av -> frameworks/av
  [ "$proj" = packages_apps_Launcher3 ] && path=packages/apps/Launcher3
  [ "$proj" = packages_modules_Bluetooth ] && path=packages/modules/Bluetooth
  [ "$proj" = hardware_motorola ] && path=hardware/motorola
  [ "$proj" = lineage-sdk ] && path=lineage-sdk
  echo "== $path"
  git -C "$tree/$path" am -3 "$d"*.patch || { echo "conflict in $path: resolve, then git am --continue"; exit 1; }
done
