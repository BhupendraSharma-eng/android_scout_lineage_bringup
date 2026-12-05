#!/usr/bin/env python3
"""Inventory EROFS inode metadata and xattrs without setting host security xattrs.
Supports standard EROFS short xattr namespaces; rejects unknown extensions.
"""
import json, os, pathlib, re, struct, subprocess, sys
image, tree, dest = sys.argv[1:]
data = pathlib.Path(image).read_bytes()
sb = 1024
if struct.unpack_from('<I', data, sb)[0] != 0xe0f5e1e2: raise ValueError('not EROFS')
block = 1 << data[sb+12]
meta, shared = struct.unpack_from('<II', data, sb+40)
if data[sb+91]: raise ValueError('long xattr prefixes unsupported')

def entry(off):
    nl, idx, vl = struct.unpack_from('<BBH', data, off)
    if idx not in (1, 2, 3, 4, 6): raise ValueError(f'unsupported xattr index {idx}')
    name = {1:'user.',2:'system.posix_acl_access',3:'system.posix_acl_default',4:'trusted.',6:'security.'}[idx] + data[off+4:off+4+nl].decode()
    val = data[off+4+nl:off+4+nl+vl]
    return name, val.hex(), (4+nl+vl+3)&~3

def attrs(nid):
    pos = meta*block+nid*32
    fmt, count = struct.unpack_from('<HH', data, pos)
    pos += 64 if fmt & 1 else 32
    if not count: return {}
    end = pos+12+4*(count-1)
    n = data[pos+4]
    ids = struct.unpack_from('<'+'I'*n, data, pos+12) if n else ()
    x = {}
    for ident in ids:
        name, val, _ = entry(shared*block+ident*4); x[name] = val
    pos += 12+4*n
    while pos < end:
        name,val,size=entry(pos); x[name]=val; pos+=size
    if pos != end: raise ValueError('invalid xattr length')
    return x
paths = ['/']
for root, dirs, files in os.walk(tree, followlinks=False):
    paths.extend('/'+os.path.relpath(os.path.join(root,n),tree) for n in dirs+files)
result = {}
for path in sorted(paths):
    text = subprocess.check_output(['dump.erofs','--path='+path,image], text=True)
    nid = int(re.search(r'NID:\s*(\d+)', text)[1])
    m = re.search(r'Uid:\s*(\d+)\s+Gid:\s*(\d+)\s+Access:\s*(\d+)', text)
    size = int(re.search(r'Size:\s*(\d+)',text)[1])
    x = attrs(nid)
    timestamp = re.search(r'Timestamp:\s*(.*)',text)[1]
    kind = 'symlink' if os.path.islink(tree+path) else 'directory' if os.path.isdir(tree+path) else 'file'
    result[path] = {'kind':kind, 'timestamp':timestamp,'uid':int(m[1]),'gid':int(m[2]),'mode':m[3], 'size':size,'xattrs':x}
    label=x.get('security.selinux')
    print(path, bytes.fromhex(label).rstrip(b'\0').decode() if label else '<missing>', sep='\t')
pathlib.Path(dest).write_text(json.dumps(result, indent=2, sort_keys=True)+'\n')
