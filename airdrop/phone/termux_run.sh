#!/system/bin/sh
# run a command inside the Termux environment as the Termux user
export PREFIX=/data/data/com.termux/files/usr HOME=/data/data/com.termux/files/home
export PATH=$PREFIX/bin LD_PRELOAD=$PREFIX/lib/libtermux-exec.so TMPDIR=$PREFIX/tmp LANG=en_US.UTF-8
cd $HOME; exec $PREFIX/bin/bash -lc "$*"
