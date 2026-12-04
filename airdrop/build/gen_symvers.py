#!/usr/bin/env python3
"""Build a Module.symvers from the CRCs the phone's own modules import.

The GKI vmlinux CRCs are not published, but every shipped .ko records the CRC
of each symbol it imports in its __versions section. Collecting them from all
modules on the device gives a symvers good enough for KBUILD_EXTRA_SYMBOLS.

usage: (as root, copy /vendor_dlkm/lib/modules/*.ko and /system_dlkm/lib/modules/*.ko to a
        readable dir, then adb pull it)
       gen_symvers.py mods > all.symvers
"""
import os, struct, sys

def versions(path):
    d = open(path, 'rb').read()
    if d[:4] != b'\x7fELF' or d[4] != 2:
        return
    shoff, = struct.unpack_from('<Q', d, 0x28)
    shentsize, shnum, shstrndx = struct.unpack_from('<HHH', d, 0x3a)
    sh = [struct.unpack_from('<IIQQQQIIQQ', d, shoff + i * shentsize) for i in range(shnum)]
    stroff = sh[shstrndx][4]
    for name, _t, _f, _a, off, size, *_ in sh:
        n = d[stroff + name:d.index(b'\0', stroff + name)]
        if n == b'__versions':
            for o in range(off, off + size, 64):      # struct modversion_info {u64 crc; char name[56];}
                crc, = struct.unpack_from('<Q', d, o)
                yield d[o + 8:o + 64].split(b'\0')[0].decode(), crc & 0xffffffff

syms = {}
for top in sys.argv[1:]:
    for root, _, files in os.walk(top):
        for f in files:
            if f.endswith('.ko'):
                for s, crc in versions(os.path.join(root, f)):
                    syms.setdefault(s, crc)
for s in sorted(syms):
    print(f'0x{syms[s]:08x}\t{s}\tvmlinux\tEXPORT_SYMBOL_GPL\t')
