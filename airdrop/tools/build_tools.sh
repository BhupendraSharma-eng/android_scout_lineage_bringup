#!/bin/bash
# Static aarch64 builds of iw, awdl_probe and owl with the Android NDK.
# Sources (unpack next to this script): libnl-3.11.0, libpcap-1.10.5, libev-4.33, iw-6.9,
# owl (github.com/seemoo-lab/owl, submodules initialised, ../patches/owl applied).
set -e
cd "$(dirname "$0")"; TL=$PWD
T=${NDK:?set NDK}/toolchains/llvm/prebuilt/linux-x86_64/bin
CC=$T/aarch64-linux-android30-clang; P=$TL/prefix; L=$TL/libnl-3.11.0
export CC AR=$T/llvm-ar RANLIB=$T/llvm-ranlib
H="--host=aarch64-linux-android --enable-static --disable-shared --prefix=$P"

( cd $L; mv -n include/linux-private/linux/in.h include/linux-private/linux/in.h.orig 2>/dev/null || true
  ac_cv_lib_pthread_pthread_mutex_lock=yes ./configure $H --disable-cli
  sed -i 's/-lpthread//g' Makefile; make -j"$(nproc)" )
( cd libpcap-1.10.5; ./configure $H --with-pcap=linux --without-libnl --disable-usb --disable-bluetooth \
    --disable-dbus --disable-rdma --disable-netmap --disable-dpdk; make -j"$(nproc)" install )
( cd libev-4.33; ./configure $H; make -j"$(nproc)" install )

NL="$L/lib/.libs/libnl-genl-3.a $L/lib/.libs/libnl-3.a"
( cd iw-6.9; make CC=$CC NO_PKG_CONFIG=1 CFLAGS="-O2 -I$L/include -DCONFIG_LIBNL30" LIBS="$NL" LDFLAGS=-static )
$CC -O2 -static -I$L/include awdl_probe.c $NL -o awdl_probe
( cd owl; $CC -O2 -static -D_GNU_SOURCE -Isrc -Iradiotap -I$P/include -I$L/include \
    daemon/owl.c daemon/core.c daemon/io.c daemon/netutils.c src/*.c radiotap/radiotap.c \
    $P/lib/libpcap.a $P/lib/libev.a $L/lib/.libs/libnl-route-3.a $NL -lm -o $TL/owl )
ls -l iw-6.9/iw awdl_probe owl
