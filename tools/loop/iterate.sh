#!/usr/bin/env bash
set -euo pipefail
if (( $# != 1 )) || [[ ! $1 =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ ]]; then
    echo "Usage: $0 <iter_name> (letters, digits, dots, underscores and hyphens)" >&2
    exit 2
fi

# Runs hold device logs (IMEI, serials, MACs can appear): keep them OUTSIDE the public repo.
RUNS_DIR=${RUNS_DIR:-$HOME/Projects/scout_dump/runs}
tools=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
mkdir -p "$RUNS_DIR"
cd -- "$RUNS_DIR"
PATH="$tools:$PATH"
out="$1"
mkdir -- "$out"
boot_watch.sh "$out" "${BOOT_WATCH_TIMEOUT:-600}"
smoke_test.sh "$out"
triage.py "$out"
PYTHONPATH="$tools" python3 -B - "$out" <<'PY'
import json
from pathlib import Path
import sys

from triage import report

current = Path(sys.argv[1])
candidates = [path for path in current.parent.iterdir()
              if path != current and (path / ".finished").is_file()]
if candidates:
    previous = max(candidates, key=lambda path: ((path / ".finished").stat().st_mtime_ns, path.name))

    def issues(path):
        data = report(path, limit=None)
        return {(section, item["issue"]): item for section, items in data["sections"].items()
                for item in items}

    def smoke(path):
        return {item["name"]: item for item in json.loads((path / "smoke.json").read_text())}

    before, after = issues(previous), issues(current)
    lines = [f"# {current.name} compared with {previous.name}"]
    for title, items, other in (("New issues", after, before), ("Resolved issues", before, after)):
        lines.extend(["", f"## {title}", ""])
        changes = sorted(items.keys() - other.keys())
        for section, name in changes:
            item = items[(section, name)]
            lines.append(f"- **{section}** · {name} ({item['count']}×, `{item['first']}`)")
        if not changes:
            lines.append("None.")

    lines.extend(["", "## Smoke test changes", ""])
    old_checks, new_checks = smoke(previous), smoke(current)
    changes = []
    for name in sorted(old_checks.keys() | new_checks.keys()):
        old, new = old_checks.get(name), new_checks.get(name)
        if old != new:
            def describe(item):
                return f"{item['status']} ({item['evidence']})" if item else "—"

            changes.append(f"- **{name}** · {describe(old)} → {describe(new)}")
    lines.extend(changes or ["None."])
    (current / "DIFF.md").write_text("\n".join(lines) + "\n", encoding="utf-8")

(current / ".finished").touch()
PY
