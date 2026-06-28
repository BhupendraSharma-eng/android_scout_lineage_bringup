#!/usr/bin/env python3
"""
Comprehensive patch script to guard all MIN/MAX macro redefinitions
in kernel_device_modules-6.1 with #ifndef guards.

The GKI kernel (6.1) defines MIN/MAX in linux/minmax.h, and the MediaTek
device modules tree has dozens of files that redefine them. With -Werror
enabled, this causes compilation failures.
"""
import os
import re
import sys

root = sys.argv[1] if len(sys.argv) > 1 else "kernel_device_modules-6.1"

# Patterns that match #define MIN(...) and #define MAX(...) macro definitions
# but NOT things like MIN_VALUE, MAX_RPMB_TRANSFER_BLK, etc.
min_re = re.compile(r'^(\s*#define\s+MIN\s*\([^)]+\)\s+.+)$', re.MULTILINE)
max_re = re.compile(r'^(\s*#define\s+MAX\s*\([^)]+\)\s+.+)$', re.MULTILINE)

patched_files = []

for dirpath, dirnames, filenames in os.walk(root):
    for fname in filenames:
        if not (fname.endswith('.c') or fname.endswith('.h')):
            continue
        fpath = os.path.join(dirpath, fname)
        try:
            with open(fpath, 'r', errors='replace') as f:
                content = f.read()
        except Exception:
            continue

        original = content

        # Guard MIN(a,b) definitions
        def guard_min(m):
            line = m.group(1)
            return '#ifndef MIN\n' + line + '\n#endif'

        content = min_re.sub(guard_min, content)

        # Guard MAX(a,b) definitions
        def guard_max(m):
            line = m.group(1)
            return '#ifndef MAX\n' + line + '\n#endif'

        content = max_re.sub(guard_max, content)

        if content != original:
            with open(fpath, 'w') as f:
                f.write(content)
            patched_files.append(fpath)

print(f'Patched {len(patched_files)} files:')
for fp in sorted(patched_files):
    print(f'  {fp}')
