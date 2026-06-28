#!/usr/bin/env python3
"""
patch_vendor_dep_chain.py — Patch vendor_available dependency chain (scoped, conflict-safe).

Seeds from modules with vendor_available in external/ only, walks transitive deps
within external/, skips modules that already have vendor:/proprietary:/device_specific:.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
from collections import deque
from pathlib import Path

LINEAGE = Path(os.environ.get("LINEAGE_ROOT", os.path.expanduser("~/android/lineage")))
SCAN_ROOTS = ["external"]  # scope: camera/media codec chain only

PATCHABLE_RE = re.compile(
    r"^(\s*)(cc_library(?:_shared|_static|_host_shared)?)\s*\{",
    re.MULTILINE,
)
DEP_PROPS = {"static_libs", "shared_libs", "whole_static_libs", "header_libs", "runtime_libs"}
VENDOR_FLAGS = ("vendor_available", "recovery_available", "vendor_ramdisk_available")
CONFLICT_FLAGS = ("vendor", "proprietary", "device_specific")


def strip_comments(text: str) -> str:
    return re.sub(r"//.*$", "", text, flags=re.MULTILINE)


def find_matching_brace(text: str, open_idx: int) -> int:
    depth = 0
    for i in range(open_idx, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return i
    return -1


def parse_block(block: str) -> dict:
    props = {"flags": set(), "deps": set()}
    for line in block.splitlines():
        line = line.strip().rstrip(",")
        if not line or line.startswith("//"):
            continue
        m = re.match(r"(\w+)\s*:\s*(.+)", line)
        if not m:
            continue
        key, val = m.group(1), m.group(2).strip()
        if val == "true" and key in VENDOR_FLAGS + CONFLICT_FLAGS:
            props["flags"].add(key)
        if key in DEP_PROPS:
            props["deps"].update(re.findall(r'"([^"]+)"', val))
    return props


def index_tree(root: Path, scan_roots: list[str]) -> dict[str, dict]:
    modules: dict[str, dict] = {}
    for scan in scan_roots:
        base = root / scan
        if not base.is_dir():
            continue
        for bp in base.rglob("Android.bp"):
            try:
                raw = bp.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            text = strip_comments(raw)
            for m in PATCHABLE_RE.finditer(text):
                brace_close = find_matching_brace(text, m.end() - 1)
                if brace_close < 0:
                    continue
                block = text[m.start() : brace_close + 1]
                name_m = re.search(r'name:\s*"([^"]+)"', block)
                if not name_m:
                    continue
                name = name_m.group(1)
                props = parse_block(block)
                modules[name] = {
                    "path": bp,
                    "flags": props["flags"],
                    "deps": props["deps"],
                    "has_vendor_available": "vendor_available" in props["flags"],
                    "has_conflict": bool(props["flags"] & set(CONFLICT_FLAGS)),
                }
    return modules


def is_seed(mod: dict) -> bool:
    return "vendor_available" in mod["flags"] or "recovery_available" in mod["flags"]


def compute_patch_set(modules: dict[str, dict]) -> set[str]:
    seeds = {n for n, m in modules.items() if is_seed(m)}
    to_patch: set[str] = set()
    queue = deque(seeds)
    seen = set(seeds)
    while queue:
        parent = queue.popleft()
        parent_mod = modules.get(parent)
        if not parent_mod:
            continue
        for dep in parent_mod["deps"]:
            dep_mod = modules.get(dep)
            if not dep_mod:
                continue
            if dep_mod["has_vendor_available"] or dep_mod["has_conflict"]:
                continue
            if dep not in to_patch:
                to_patch.add(dep)
            if dep not in seen:
                seen.add(dep)
                queue.append(dep)
    return to_patch


def apply_patch(name: str, mod: dict) -> bool:
    path = mod["path"]
    raw = path.read_text(encoding="utf-8")
    anchor = f'name: "{name}"'
    idx = raw.find(anchor)
    if idx < 0:
        return False
    snippet = raw[idx : idx + 300]
    if "vendor_available" in snippet.split("}")[0]:
        return False
    pattern = rf'(name:\s*"{re.escape(name)}",\s*\n)'
    new_raw, n = re.subn(pattern, rf'\1    vendor_available: true,\n', raw, count=1)
    if n == 0:
        return False
    path.write_text(new_raw, encoding="utf-8")
    return True


def git_reset_patched_repos(root: Path) -> None:
    """Reset any repo with dirty Android.bp under scan roots."""
    for scan in SCAN_ROOTS:
        base = root / scan
        if not base.is_dir():
            continue
        repos: set[Path] = set()
        for bp in base.rglob("Android.bp"):
            git_dir = bp.parent
            while git_dir > base:
                if (git_dir / ".git").exists():
                    repos.add(git_dir)
                    break
                git_dir = git_dir.parent
        for repo in repos:
            r = subprocess.run(
                ["git", "-C", str(repo), "diff", "--quiet", "Android.bp"],
                capture_output=True,
            )
            if r.returncode != 0:
                subprocess.run(["git", "-C", str(repo), "checkout", "--", "Android.bp"], check=False)
                print(f"  reset {repo.relative_to(root)}")


def main() -> int:
    print("Resetting prior Android.bp edits in external/ ...")
    git_reset_patched_repos(LINEAGE)

    print(f"Indexing external/ modules under {LINEAGE} ...")
    modules = index_tree(LINEAGE, SCAN_ROOTS)
    print(f"  Found {len(modules)} cc_library* modules in external/")

    to_patch = compute_patch_set(modules)
    print(f"  Scoped patch set: {len(to_patch)} modules")

    patched = 0
    for name in sorted(to_patch):
        if apply_patch(name, modules[name]):
            rel = modules[name]["path"].relative_to(LINEAGE)
            print(f"  patched {name} ({rel})")
            patched += 1

    print(f"\nPatched {patched}/{len(to_patch)} modules")

    # Verify
    modules2 = index_tree(LINEAGE, SCAN_ROOTS)
    remaining = compute_patch_set(modules2)
    if remaining:
        print(f"WARN: {len(remaining)} still unresolved: {sorted(remaining)[:10]}")
    else:
        print("Closure complete within external/.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
