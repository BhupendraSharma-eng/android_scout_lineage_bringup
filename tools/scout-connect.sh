#!/bin/bash
# scout-connect.sh — Ensure SSH to scout build server (updates IP/SG, opens ControlMaster)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE="$(cd "${SCRIPT_DIR}/.." && pwd)"
KEY_FILE="${SCOUT_KEY_FILE:-${HOME}/.ssh/scout-build-key.pem}"
SSH_CONFIG="${HOME}/.ssh/config"
SSH_HOST="scout-build"
SSH_HOST_TS="scout-build-ts"
REGION="${AWS_REGION:-ap-south-1}"
SG_NAME="scout-build-sg"
KEY_NAME="scout-build-key"
TS_IP="100.74.30.120"
QUIET=false

[[ "${1:-}" == "--quiet" ]] && QUIET=true

log() { $QUIET || echo "$@"; }

die() { echo "ERROR: $*" >&2; exit 1; }

[[ -f "${KEY_FILE}" ]] || die "Missing key: ${KEY_FILE}"

# --- Update security group for current IP ---
MY_IP="$(curl -4 -sf --max-time 5 https://checkip.amazonaws.com || curl -4 -sf --max-time 5 ifconfig.me)"
[[ -n "${MY_IP}" ]] || die "Could not detect public IPv4"

SG_ID="$(aws ec2 describe-security-groups \
    --filters "Name=group-name,Values=${SG_NAME}" \
    --query "SecurityGroups[0].GroupId" --output text --region "${REGION}" 2>/dev/null || true)"

if [[ -n "${SG_ID}" && "${SG_ID}" != "None" ]] && aws sts get-caller-identity >/dev/null 2>&1; then
    HAS_RULE="$(aws ec2 describe-security-groups --group-ids "${SG_ID}" --region "${REGION}" \
        --query "SecurityGroups[0].IpPermissions[?FromPort==\`22\`].IpRanges[?CidrIp==\`${MY_IP}/32\`]" --output text 2>/dev/null || true)"
    if [[ -z "${HAS_RULE}" ]]; then
        log "Updating SG ${SG_ID}: allow SSH from ${MY_IP}/32"
        # Remove other /32 SSH rules, add ours
        aws ec2 describe-security-groups --group-ids "${SG_ID}" --region "${REGION}" \
            --query 'SecurityGroups[0].IpPermissions[?FromPort==`22`].IpRanges[].CidrIp' --output text 2>/dev/null \
            | tr '\t' '\n' | while read -r cidr; do
                [[ -n "${cidr}" ]] && aws ec2 revoke-security-group-ingress \
                    --group-id "${SG_ID}" --protocol tcp --port 22 --cidr "${cidr}" --region "${REGION}" 2>/dev/null || true
            done
        aws ec2 authorize-security-group-ingress \
            --group-id "${SG_ID}" --protocol tcp --port 22 --cidr "${MY_IP}/32" --region "${REGION}" >/dev/null
    fi
fi

# --- Discover instance public IP ---
PUBLIC_IP="${SCOUT_PUBLIC_IP:-}"
if [[ -z "${PUBLIC_IP}" ]] && aws sts get-caller-identity >/dev/null 2>&1; then
    PUBLIC_IP="$(aws ec2 describe-instances \
        --filters "Name=instance-state-name,Values=running" "Name=key-name,Values=${KEY_NAME}" \
        --query 'Reservations[0].Instances[0].PublicIpAddress' --output text --region "${REGION}" 2>/dev/null || true)"
fi
if [[ ( -z "${PUBLIC_IP}" || "${PUBLIC_IP}" == "None" ) && -f "${WORKSPACE}/.scout-host" ]]; then
    PUBLIC_IP="$(cat "${WORKSPACE}/.scout-host")"
fi
if [[ -z "${PUBLIC_IP}" || "${PUBLIC_IP}" == "None" ]]; then
  die "No public IP. Set SCOUT_PUBLIC_IP, write ${WORKSPACE}/.scout-host, or run 'aws login'"
fi
echo "${PUBLIC_IP}" > "${WORKSPACE}/.scout-host"

log "Instance public IP: ${PUBLIC_IP}"

# --- Write ~/.ssh/config blocks ---
mkdir -p "${HOME}/.ssh/sockets"
chmod 700 "${HOME}/.ssh" "${HOME}/.ssh/sockets"

MARKER_BEGIN="# BEGIN scout-build (managed by scout-connect.sh)"
MARKER_END="# END scout-build"

COMMON_OPTS="
    User ubuntu
    IdentityFile ${KEY_FILE}
    StrictHostKeyChecking accept-new
    ControlMaster auto
    ControlPath ${HOME}/.ssh/sockets/%r@%h:%p
    ControlPersist 24h
    ServerAliveInterval 30
    ServerAliveCountMax 6
    ConnectTimeout 15"

# Strip old managed block
if [[ -f "${SSH_CONFIG}" ]]; then
    awk -v b="${MARKER_BEGIN}" -v e="${MARKER_END}" '
        $0==b {skip=1; next}
        $0==e {skip=0; next}
        !skip {print}
    ' "${SSH_CONFIG}" > "${SSH_CONFIG}.tmp" && mv "${SSH_CONFIG}.tmp" "${SSH_CONFIG}"
fi

{
    echo "${MARKER_BEGIN}"
    echo "Host ${SSH_HOST}"
    echo "    HostName ${PUBLIC_IP}"
    echo "${COMMON_OPTS}"
    echo ""
    echo "Host ${SSH_HOST_TS}"
    echo "    HostName ${TS_IP}"
    echo "${COMMON_OPTS}"
    echo "${MARKER_END}"
} >> "${SSH_CONFIG}"
chmod 600 "${SSH_CONFIG}"

# --- Pick reachable host: prefer Tailscale if Mac is on tailnet ---
TARGET="${SSH_HOST}"
if tailscale status >/dev/null 2>&1; then
    if ssh -o BatchMode=yes -o ConnectTimeout=5 "${SSH_HOST_TS}" true 2>/dev/null; then
        TARGET="${SSH_HOST_TS}"
        log "Using Tailscale: ${SSH_HOST_TS} (${TS_IP})"
    else
        log "Tailscale host unreachable; using public IP: ${SSH_HOST} (${PUBLIC_IP})"
    fi
else
    log "Tailscale not active locally; using public IP: ${SSH_HOST} (${PUBLIC_IP})"
fi

# --- Open ControlMaster (background) if not already up ---
if ssh -O check "${TARGET}" 2>/dev/null; then
    log "SSH master connection already active (${TARGET})"
else
    log "Opening persistent SSH master to ${TARGET}..."
    ssh -fN "${TARGET}"
    log "Master connection established (persists 24h via ControlPersist)"
fi

$QUIET || echo "Ready: ssh ${TARGET}  |  scout-exec.sh 'command'"
