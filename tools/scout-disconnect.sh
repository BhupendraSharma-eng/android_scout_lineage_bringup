#!/bin/bash
# scout-disconnect.sh — Close persistent SSH master connection
set -euo pipefail
for HOST in scout-build-ts scout-build; do
    ssh -O exit "${HOST}" 2>/dev/null && echo "Closed master: ${HOST}" || true
done
