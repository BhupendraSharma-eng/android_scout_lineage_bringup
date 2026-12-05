#!/usr/bin/env python3
"""Compare all common modversion CRCs against every stock vendor module."""
import pathlib, struct, sys

def versions(path):
    data = path.read_bytes()
    if data[:5] != b'\x7fELF\x02' or data[5] != 1:
        raise ValueError(f'{path}: expected little-endian ELF64')
    off = struct.unpack_from('<Q', data, 40)[0]
    entsize, count, strings = struct.unpack_from('<HHH', data, 58)
    sections = [struct.unpack_from('<IIQQQQIIQQ', data, off + i * entsize) for i in range(count)]
    st = sections[strings][4]
    for name, _, _, _, offset, size, *_ in sections:
        if data[st+name:data.index(b'\0', st+name)] == b'__versions':
            if size % 64: raise ValueError(f'{path}: malformed __versions')
            return {data[i+8:i+64].split(b'\0')[0].decode(): struct.unpack_from('<Q', data, i)[0] for i in range(offset, offset+size, 64)}
    raise ValueError(f'{path}: no __versions')

new = versions(pathlib.Path(sys.argv[1])); total = 0; wlan = 0; errors = []
for path in sorted(pathlib.Path(sys.argv[2]).rglob('*.ko')):
    try: stock = versions(path)
    except ValueError as e:
        if 'no __versions' in str(e): continue
        raise
    common = new.keys() & stock.keys(); total += len(common)
    if path.name == 'wlan_drv_gen4m_6878.ko': wlan = len(common)
    errors += [f'{path.name}: {key}: new={new[key]:08x} stock={stock[key]:08x}' for key in sorted(common) if new[key] != stock[key]]
print(f'CRC comparisons: {total} shared symbol occurrences, {wlan} with stock WLAN, {len(errors)} mismatches')
if errors: print('\n'.join(errors), file=sys.stderr)
if errors or not wlan or not total: sys.exit(1)
