#!/bin/bash
# scout-exec.sh — Run a command on scout build server via persistent SSH master
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
"${SCRIPT_DIR}/scout-connect.sh" --quiet

# Prefer Tailscale if reachable, else public IP
if ssh -o BatchMode=yes -o ConnectTimeout=3 scout-build-ts true 2>/dev/null; then
    HOST=scout-build-ts
else
    HOST=scout-build
fi

exec ssh "${HOST}" "$@"
