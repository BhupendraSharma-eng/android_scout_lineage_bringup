#!/usr/bin/env python3
# Scan blob NEEDED entries against frozen aidl_interface versions in the source tree.
import os, re, subprocess, sys, json, collections
SRC = os.path.expanduser('~/android/lineage')
PROP = os.path.join(SRC, 'vendor/motorola/scout/proprietary')
LIST = os.path.join(SRC, 'device/motorola/scout/proprietary-files.txt')

# 1. frozen versions: <...>/aidl_api/<iface>/<N>/ directories
frozen = collections.defaultdict(set)
out = subprocess.run(['bash', '-c', f"cd {SRC} && find . -path ./out -prune -o -path ./.repo -prune -o -type d -path '*/aidl_api/*' -regex '.*/aidl_api/[^/]+/[0-9]+' -print"],
                     capture_output=True, text=True).stdout.split()
for d in out:
    parts = d.split('/')
    frozen[parts[-2]].add(int(parts[-1]))
# interfaces that exist in source (have an aidl_api dir, frozen or not)
known = set(frozen)
out2 = subprocess.run(['bash', '-c', f"cd {SRC} && find . -path ./out -prune -o -path ./.repo -prune -o -type d -path '*/aidl_api/*' -regex '.*/aidl_api/[^/]+' -print"],
                      capture_output=True, text=True).stdout.split()
for d in out2:
    known.add(d.split('/')[-1])

entries = []
for l in open(LIST):
    l = l.strip()
    if not l or l.startswith('#'): continue
    entries.append(l.lstrip('-').split(';')[0].split(':')[0].split('|')[0])
blob_names = {os.path.basename(p) for p in entries}

RE = re.compile(r'^(.+)-V(\d+)-(ndk|cpp)\.so$')
fix = collections.defaultdict(dict)    # blob path -> {old: new}
keep_blob = set(); problems = []
for p in entries:
    f = os.path.join(PROP, p)
    if not os.path.isfile(f) or open(f, 'rb').read(4) != b'\x7fELF': continue
    r = subprocess.run(['readelf', '-dW', f], capture_output=True, text=True).stdout
    for n in re.findall(r'\(NEEDED\)\s+Shared library: \[([^\]]+)\]', r):
        m = RE.match(n)
        if not m: continue
        iface, ver, kind = m.group(1), int(m.group(2)), m.group(3)
        if iface not in known:
            if n not in blob_names: problems.append(f'{p}: needs {n} (not in source, not a blob)')
            continue
        fv = frozen.get(iface, set())
        if ver in fv: continue                       # source provides a frozen copy
        if n in blob_names: keep_blob.add(n); continue   # stock lib shipped; leave it
        if not fv:
            problems.append(f'{p}: needs {n}, source {iface} has no frozen version'); continue
        new = f'{iface}-V{max(v for v in fv if v <= ver) if any(v <= ver for v in fv) else max(fv)}-{kind}.so'
        fix[p][n] = new
print(json.dumps({'fixups': fix, 'stock_iface_blobs_shipped': sorted(keep_blob), 'problems': problems}, indent=1))
