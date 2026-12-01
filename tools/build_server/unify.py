#!/usr/bin/env python3
"""Iterate Soong analysis; resolve 'multiple versions of the same aidl_interface' by moving every
blob that links the lower version to the higher one (patchelf --replace-needed). Interfaces that
stock vendor HALs *serve* are never auto-upgraded (server ABI); those are reported and the loop stops."""
import json, os, re, subprocess, sys, glob
SRC = os.path.expanduser('~/android/lineage')
P = f'{SRC}/vendor/motorola/scout/proprietary'
PE = f'{SRC}/prebuilts/extract-tools/linux-x86/bin/patchelf-0_18'
STATE = os.path.expanduser('~/scout_build/unify.json')
state = json.load(open(STATE)) if os.path.exists(STATE) else {'maps': {}, 'files': {}}

served = set()
# Reviewed by hand: the lower version is only linked by *clients*; the stock server already uses the higher one.
REVIEWED = {
    'android.hardware.graphics.allocator',   # V1: camera gralloc client helpers; server is allocator-V2-service
}
for x in glob.glob(f'{P}/vendor/etc/vintf/manifest/*.xml') + glob.glob(f'{P}/vendor/odm/etc/vintf/*.xml'):
    served |= set(re.findall(r'<name>([^<@]+)</name>', open(x, errors='ignore').read()))

def elfs():
    for root, _, fs in os.walk(P):
        for f in fs:
            p = os.path.join(root, f)
            if not os.path.islink(p):
                with open(p, 'rb') as h:
                    if h.read(4) == b'\x7fELF': yield p

def needed(p):
    out = subprocess.run(['readelf', '-dW', p], capture_output=True, text=True).stdout
    return re.findall(r'\(NEEDED\)\s+Shared library: \[([^\]]+)\]', out)

def soong():
    r = subprocess.run(['bash', '-c', f'cd {SRC} && unset WITH_ADB_INSECURE && source build/envsetup.sh >/dev/null && breakfast scout user >/dev/null 2>&1 && m nothing'],
                       capture_output=True, text=True)
    open(os.path.expanduser('~/scout_build/soong_iter.log'), 'w').write(r.stdout + r.stderr)
    return r.returncode, r.stdout + r.stderr

for it in range(1, 25):
    rc, log = soong()
    if rc == 0:
        print(f'iter {it}: SOONG OK'); break
    pairs = set(re.findall(r'multiple versions of the same aidl_interface: (\S+?)-V(\d+)-ndk-source, \1-V(\d+)-ndk-source', log))
    if not pairs:
        print(f'iter {it}: other error'); print('\n'.join(l for l in log.splitlines() if l.startswith('error:'))[:3000]); break
    stop = False; changed = 0
    for iface, a, b in sorted(pairs):
        lo, hi = sorted((int(a), int(b)))
        if iface in served and iface not in REVIEWED:
            print(f'iter {it}: STOP {iface} V{lo}/V{hi} is served by a stock HAL - needs manual decision'); stop = True; continue
        old, new = f'{iface}-V{lo}-ndk.so', f'{iface}-V{hi}-ndk.so'
        state['maps'][old] = new
        for p in elfs():
            if old in needed(p):
                subprocess.run([PE, '--replace-needed', old, new, p], check=True)
                state['files'].setdefault(os.path.relpath(p, P), {})[old] = new; changed += 1
        print(f'iter {it}: {old} -> {new}')
    json.dump(state, open(STATE, 'w'), indent=1)
    if stop or not changed:
        if not changed and not stop: print(f'iter {it}: nothing to patch'); 
        break
    subprocess.run(['bash', '-c', f'cd {SRC}/device/motorola/scout && ./setup-makefiles.py > ~/scout_build/setup.log 2>&1'], check=True)
print('maps:', json.dumps(state['maps']))
