#!/usr/bin/env bash
# Build in a disposable output tree; source repositories are never modified.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/scoutdrop.lock"
: "${AIRDROP_ROOT:=$HOME/Projects/scout_dump/airdrop}"
: "${DRIVER_REPO:=$AIRDROP_ROOT/wlan-core-gen4m}" "${OWLY_REPO:=$AIRDROP_ROOT/ext/owly}"
: "${MTK_TOP:=$AIRDROP_ROOT/lb}" "${BUILD_INPUTS:=$AIRDROP_ROOT/build}"
: "${KSRC:=$HOME/Projects/kernel_motorola_scout}" "${KOUT:=$MTK_TOP/kout}"
: "${KERNEL_CLANG:=$AIRDROP_ROOT/clang-r547379}" "${NDK:=$HOME/Android/Sdk/ndk/30.0.16248370}"
: "${SOURCE_DATE_EPOCH:=1230768000}" "${KBUILD_BUILD_USER:=scoutdrop}" "${KBUILD_BUILD_HOST:=scoutdrop}"
export SOURCE_DATE_EPOCH KBUILD_BUILD_USER KBUILD_BUILD_HOST
export KBUILD_BUILD_TIMESTAMP="$(date -u -d "@$SOURCE_DATE_EPOCH" "+%a %b %d %T UTC %Y")"
: "${TOOLS_SOURCE:=$AIRDROP_ROOT/tools}" "${OUT:=$PWD/out}" "${OWLY_PACKAGES:=owly-cli owlyd}"
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
destination=$OUT
work=$(mktemp -d "$OUT/build.XXXXXXXX")
OUT=$work/artifacts
mkdir -p "$OUT"
echo "Build directory: $work"
toolchain=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
export PATH="$KERNEL_CLANG/bin:$HOME/.cargo/bin:$PATH"
archive() { mkdir -p "$3"; git -C "$1" archive "$2" | tar -x -C "$3"; }
apply_series() { local src=$1 dir=$2 p; for p in "$dir"/*.patch; do git -C "$src" apply "$p"; done; }
series_hash() { (cd "$1"; sha256sum ./*.patch | sha256sum | cut -d' ' -f1); }
archive "$DRIVER_REPO" "$DRIVER_BASE" "$work/driver"
apply_series "$work/driver" "$here/patches/wlan-core-gen4m"
archive "$DRIVER_REPO" "$DRIVER_PIN" "$work/driver-pin"
diff -qr --no-dereference --exclude="*.cmd" --exclude="*.mod" --exclude="*.order" "$work/driver" "$work/driver-pin" >/dev/null || { echo "Driver patch series does not match DRIVER_PIN" >&2; exit 1; }
archive "$OWLY_REPO" "$OWLY_BASE" "$work/owly"
apply_series "$work/owly" "$here/patches/owly"
# Mirror the dependency layout using read-only links, while driver and kernel output are private.
conn=$work/top/vendor/mediatek/kernel_modules/connectivity
mkdir -p "$conn/wlan/core"
for name in common connfem conninfra; do ln -s "$MTK_TOP/vendor/mediatek/kernel_modules/connectivity/$name" "$conn/$name"; done
ln -s "$MTK_TOP/vendor/mediatek/kernel_modules/connectivity/wlan/adaptor" "$conn/wlan/adaptor"
ln -s "$work/driver" "$conn/wlan/core/gen4m"
ln -s "$MTK_TOP/kernel_device_modules-6.1" "$work/top/kernel_device_modules-6.1"
cp -a "$KOUT" "$work/kout"
TOP="$work/top" KOUT="$work/kout" KSRC="$KSRC" SYMVERS="$BUILD_INPUTS/all.symvers" "$here/build/build_wlan.sh" DRIVER_BUILD_DATE="$(date -u -d "@$SOURCE_DATE_EPOCH" +%Y%m%d%H%M%S)"
"$toolchain/llvm-strip" --strip-debug -o "$OUT/wlan_drv_gen4m_6878.ko" "$work/driver/wlan_drv_gen4m_6878.ko"
vermagic=$(modinfo -F vermagic "$OUT/wlan_drv_gen4m_6878.ko")
[[ $vermagic == 6.1.157* ]] || { echo "Unexpected vermagic: $vermagic" >&2; exit 1; }
size=$("$toolchain/llvm-readelf" -SW "$OUT/wlan_drv_gen4m_6878.ko" | awk '$2 == ".gnu.linkonce.this_module" {print $6}')
[[ $((16#$size)) == $((0x440)) ]] || { echo "Unexpected this_module size: $size" >&2; exit 1; }
# Optional fast verification of the kernel artifact; normal builds continue below.
if [[ ${DRIVER_ONLY:-0} == 1 ]]; then
 cp "$OUT/wlan_drv_gen4m_6878.ko" "$destination/"
 sha256sum "$destination/wlan_drv_gen4m_6878.ko"
 exit 0
fi
export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$toolchain/aarch64-linux-android30-clang"
export CC_aarch64_linux_android="$CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER" AR_aarch64_linux_android="$toolchain/llvm-ar"
args=(); for pkg in $OWLY_PACKAGES; do args+=(-p "$pkg"); done
(cd "$work/owly"; cargo build --locked --release --target aarch64-linux-android "${args[@]}")
target_dir=${CARGO_TARGET_DIR:-$work/owly/target}
for bin in owly owlyd scoutdropd; do [[ -f $target_dir/aarch64-linux-android/release/$bin ]] && cp "$target_dir/aarch64-linux-android/release/$bin" "$OUT/$bin"; done
for spec in "iw-6.9.tar.xz:$IW_SHA256" "libnl-3.11.0.tar.gz:$LIBNL_SHA256"; do
 file=${spec%%:*}; hash=${spec#*:}; echo "$hash  $TOOLS_SOURCE/$file" | sha256sum -c -; tar xf "$TOOLS_SOURCE/$file" -C "$work"; done
cc=$toolchain/aarch64-linux-android30-clang; nl=$work/libnl-3.11.0
(cd "$nl"; mv include/linux-private/linux/in.h include/linux-private/linux/in.h.orig; printf "#include_next <linux/in.h>\n" > include/linux-private/linux/in.h; CC="$cc" AR="$toolchain/llvm-ar" RANLIB="$toolchain/llvm-ranlib" ac_cv_lib_pthread_pthread_mutex_lock=yes ./configure --host=aarch64-linux-android --enable-static --disable-shared --disable-cli; sed -i 's/-lpthread//g' Makefile; make -j"${JOBS:-$(nproc)}")
libs="$nl/lib/.libs/libnl-genl-3.a $nl/lib/.libs/libnl-3.a"
(cd "$work/iw-6.9"; make -j"${JOBS:-$(nproc)}" CC="$cc" NO_PKG_CONFIG=1 CFLAGS="-O2 -I$nl/include -DCONFIG_LIBNL30" LIBS="$libs" LDFLAGS=-static)
cp "$work/iw-6.9/iw" "$OUT/iw"
"$cc" -O2 -static -I"$nl/include" "$here/tools/awdl_probe.c" $libs -o "$OUT/awdl_probe"
printf "kernel_commit=%s\nall_symvers_sha256=%s\nkernel_clang_dir=%s\nkernel_clang_dir_name_sha256=%s\nkernel_config_sha256=%s\nsource_date_epoch=%s\n" "$(git -C "$KSRC" rev-parse HEAD)" "$(sha256sum "$BUILD_INPUTS/all.symvers" | cut -d' ' -f1)" "$(basename "$KERNEL_CLANG")" "$(printf %s "$(basename "$KERNEL_CLANG")" | sha256sum | cut -d' ' -f1)" "$(sha256sum "$KOUT/.config" | cut -d' ' -f1)" "$SOURCE_DATE_EPOCH" > "$OUT/BUILD_INPUTS.txt"
driver_patch=$(series_hash "$here/patches/wlan-core-gen4m"); owly_patch=$(series_hash "$here/patches/owly")
: > "$OUT/MANIFEST.txt"
for f in wlan_drv_gen4m_6878.ko owly owlyd scoutdropd awdl_probe iw; do
 [[ -f $OUT/$f ]] || continue
 case $f in wlan*) source=$DRIVER_PIN; patches=$driver_patch;; owly*|scoutdropd) source=$OWLY_BASE; patches=$owly_patch;; iw) source=$IW_SHA256; patches=none;; awdl_probe) source=$(sha256sum "$here/tools/awdl_probe.c" | cut -d' ' -f1); patches=none;; esac
 printf '%s source=%s patch_series_sha256=%s sha256=%s\n' "$f" "$source" "$patches" "$(sha256sum "$OUT/$f" | cut -d' ' -f1)" | tee -a "$OUT/MANIFEST.txt"
done

cp "$OUT"/* "$destination/"
