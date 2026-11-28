import sys
sys.path.insert(0, sys.argv[1])
from extract_utils.file import File
n = bad = 0
seen = {}
for i, line in enumerate(open(sys.argv[2]), 1):
    s = line.strip()
    if not s or s.startswith('#'):
        continue
    n += 1
    try:
        f = File(s)
    except Exception as e:
        bad += 1; print(f'line {i}: {e}: {s}')
        continue
    if f.dst in seen:
        bad += 1; print(f'line {i}: duplicate dst {f.dst} (first at {seen[f.dst]})')
    seen[f.dst] = i
print(f'parsed {n} entries, {bad} problems')
