#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
: "${STOCK_IMAGE:=$HOME/Projects/android_device_motorola_scout/prebuilts/vendor_dlkm.img}"
: "${FILE_CONTEXTS:=$HOME/Projects/scout_dump/fs/vendor/etc/selinux/vendor_file_contexts}"
: "${PLAT_FILE_CONTEXTS:=$HOME/Projects/scout_dump/fs/system/system/etc/selinux/plat_file_contexts}"
: "${OUT:=$PWD/out}" "${MODULE:=$OUT/wlan_drv_gen4m_6878.ko}" "${SOURCE_DATE_EPOCH:=1230768000}"
for tool in fsck.erofs dump.erofs mkfs.erofs modinfo python3; do
 command -v "$tool" >/dev/null || { echo "Missing $tool; Fedora package: erofs-utils (install without sudo via your administrator)." >&2; exit 1; }
done
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
work=$(mktemp -d "$OUT/vendor-dlkm.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
img="$work/vendor_dlkm.img"; tree="$work/tree"; verify="$work/verify"
exec > >(tee "$OUT/vendor_dlkm-report.txt") 2>&1
printf 'Stock image: %s\n' "$STOCK_IMAGE"
dump.erofs -s "$STOCK_IMAGE" | tee "$work/super"
grep -Eq 'Filesystem blocksize:[[:space:]]+4096$' "$work/super" || { echo 'Unsupported block size'; exit 1; }
grep -q 'lz4_0padding' "$work/super" || { echo 'Unsupported compression features; inspect manually'; exit 1; }
fsck.erofs "$STOCK_IMAGE"
fsck.erofs --extract="$tree" --no-xattrs --preserve-perms "$STOCK_IMAGE"
python3 "$here/erofs_inventory.py" "$STOCK_IMAGE" "$tree" "$OUT/vendor_dlkm-stock.json" > "$OUT/vendor_dlkm-stock-labels.txt"
python3 "$here/check_module_crcs.py" "$MODULE" "$tree"
stock_module="$tree/lib/modules/wlan_drv_gen4m_6878.ko"
if [[ $(modinfo -F name "$MODULE") != $(modinfo -F name "$stock_module") ]]; then echo 'Module internal name differs' >&2; exit 1; fi
if [[ $(modinfo -F alias "$MODULE") != $(modinfo -F alias "$stock_module") ]]; then echo 'Module aliases differ; regenerate indexes before proceeding' >&2; exit 1; fi
mods="$tree/lib/modules"; name=wlan_drv_gen4m_6878
cp -p "$mods/$name.ko" "$mods/${name}_stock.ko"
cat "$MODULE" > "$mods/$name.ko"
python3 - "$mods" "$name" <<'PY'
import pathlib,sys
p=pathlib.Path(sys.argv[1]); name=sys.argv[2]; dep=p/'modules.dep'
s=dep.read_text(); lines=s.splitlines(keepends=True)
matches=[x for x in lines if x.split(':',1)[0].split('/')[-1] == name+'.ko']
if len(matches)!=1: raise SystemExit('expected exactly one WLAN modules.dep entry')
stock=matches[0].replace(name+'.ko:',name+'_stock.ko:',1)
dep.write_text(s+('' if s.endswith('\n') else '\n')+stock)
load=(p/'modules.load').read_text().splitlines()
if any(x.strip().split('/')[-1] == name+'_stock.ko' for x in load): raise SystemExit('stock appears in modules.load')
if sum(x.strip().split('/')[-1] == name+'.ko' for x in load)!=1: raise SystemExit('expected exactly one patched WLAN in modules.load')
for item in stock.split(':',1)[1].split():
 if item.startswith('/vendor_dlkm/') and not (p.parent.parent / item.removeprefix('/vendor_dlkm/')).exists(): raise SystemExit(f'missing dependency: {item}')
PY
uuid=$(awk '/Filesystem UUID:/ {print $3}' "$work/super")
[[ $uuid =~ ^[0-9a-fA-F-]{36}$ ]] || { echo "Invalid stock UUID"; exit 1; }
cat "$PLAT_FILE_CONTEXTS" "$FILE_CONTEXTS" > "$work/file_contexts"
mkfs.erofs --workers=1 -U "$uuid" -b4096 -zlz4hc -T"$SOURCE_DATE_EPOCH" --all-root --file-contexts="$work/file_contexts" --mount-point=/vendor_dlkm "$img" "$tree"
fsck.erofs "$img"
dump.erofs -s "$img" | tee "$work/new-super"
grep -Eq 'Filesystem blocksize:[[:space:]]+4096$' "$work/new-super" || { echo 'Rebuilt block size mismatch'; exit 1; }
grep -q 'lz4_0padding' "$work/new-super" || { echo 'Rebuilt compression feature mismatch'; exit 1; }
fsck.erofs --extract="$verify" --no-xattrs --preserve-perms "$img"
python3 "$here/erofs_inventory.py" "$img" "$verify" "$OUT/vendor_dlkm-new.json" > "$OUT/vendor_dlkm-new-labels.txt"
python3 - "$OUT/vendor_dlkm-stock.json" "$OUT/vendor_dlkm-new.json" <<'PY'
import json,sys
a,b=(json.load(open(p)) for p in sys.argv[1:]); wlan='/lib/modules/wlan_drv_gen4m_6878.ko'; stock=wlan[:-3]+'_stock.ko'; dep='/lib/modules/modules.dep'
if set(b)!=set(a)|{stock}: raise SystemExit('Unexpected image path changes: '+repr(set(a)^set(b)))
for p in sorted(b):
 old=a[wlan if p==stock else p]; new=b[p]
 for key in old:
  if key=='size' and (p in (wlan,dep) or old['kind']=='directory'): continue
  if old[key]!=new[key]: raise SystemExit(f'{p}: {key} differs: {old[key]} != {new[key]}')
 if 'security.selinux' not in new['xattrs']: raise SystemExit(f'{p}: missing SELinux label')
print(f'Verified {len(b)} paths: modes, uid/gid, xattrs/labels, sizes (except changed files).')
PY
python3 - "$tree" "$verify" <<'PY2'
import os, pathlib, sys
left,right=map(pathlib.Path,sys.argv[1:])
for root, dirs, files in os.walk(left, followlinks=False):
 for n in dirs+files:
  a=pathlib.Path(root)/n; b=right/a.relative_to(left)
  if a.is_symlink():
   if not b.is_symlink() or os.readlink(a)!=os.readlink(b): raise SystemExit(f'symlink differs: {a}')
  elif a.is_file() and a.read_bytes()!=b.read_bytes(): raise SystemExit(f'content differs: {a}')
print('Verified all extracted file contents and symlinks.')
PY2
cmp "$verify/lib/modules/${name}_stock.ko" "$mods/${name}_stock.ko"
cmp "$verify/lib/modules/$name.ko" "$MODULE"
for x in "$verify/lib/modules/$name.ko" "$verify/lib/modules/${name}_stock.ko"; do echo "modinfo $x"; modinfo "$x"; done
python3 - "$img" <<'PY2'
import pathlib,struct,sys
p=pathlib.Path(sys.argv[1]); b=p.read_bytes(); blocks=struct.unpack_from('<I',b,1024+36)[0]; size=blocks*(1<<b[1024+12])
if len(b)!=size: raise SystemExit(f'Image has trailing data: {len(b)} != {size}')
print(f'Raw filesystem length: {size} bytes (no trailing AVB footer).')
PY2
sha256sum "$img"
cp "$img" "$OUT/vendor_dlkm.img"
echo 'Raw image verified; no AVB footer was added.'
