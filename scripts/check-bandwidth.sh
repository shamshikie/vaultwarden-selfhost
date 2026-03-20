#!/usr/bin/env bash
# =============================================================================
# scripts/check-bandwidth.sh
#
# Monthly bandwidth check for GCE e2-micro free tier.
# GCE free tier allows 1 GB/month egress to most destinations.
# Sends a webhook alert (Slack / Mattermost) when usage exceeds
# BANDWIDTH_THRESHOLD_MB (default: 800 MiB).
#
# Dependencies: vnstat, curl, jq
#   sudo apt install -y vnstat jq curl
#   sudo systemctl enable --now vnstat
#
# Cron (every hour):
#   0 * * * * /home/YOUR_USER/vaultwarden-selfhost/scripts/check-bandwidth.sh \
#             >> /home/YOUR_USER/vaultwarden-bandwidth.log 2>&1
# =============================================================================

set -euo pipefail

# ---------------------------------------------------------------------------
# Load WEBHOOK_URL and BANDWIDTH_THRESHOLD_MB from .env (repo root)
# ---------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/../.env"

if [[ -f "${ENV_FILE}" ]]; then
    WEBHOOK_URL=$(grep -E '^WEBHOOK_URL=' "${ENV_FILE}" | cut -d'=' -f2- || true)
    BANDWIDTH_THRESHOLD_MB=$(grep -E '^BANDWIDTH_THRESHOLD_MB=' "${ENV_FILE}" | cut -d'=' -f2- || true)
fi

WEBHOOK_URL="${WEBHOOK_URL:-}"
BANDWIDTH_THRESHOLD_MB="${BANDWIDTH_THRESHOLD_MB:-800}"

if [[ -z "${WEBHOOK_URL}" ]]; then
    echo "ERROR: WEBHOOK_URL is not set in ${ENV_FILE}" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Detect the primary network interface (the one carrying the default route)
# GCE interfaces can be ens4 or eth0 depending on the OS image version.
# ---------------------------------------------------------------------------
PRIMARY_IFACE=$(ip route show default | awk '/default/ {print $5; exit}')

if [[ -z "${PRIMARY_IFACE}" ]]; then
    echo "ERROR: Could not detect primary network interface." >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Check dependencies
# ---------------------------------------------------------------------------
for cmd in vnstat jq curl; do
    if ! command -v "${cmd}" &>/dev/null; then
        echo "ERROR: '${cmd}' is not installed. Run: sudo apt install -y ${cmd}" >&2
        exit 1
    fi
done

# ---------------------------------------------------------------------------
# Get this month's total traffic (rx + tx) in bytes via vnstat JSON output
# ---------------------------------------------------------------------------
VNSTAT_JSON=$(vnstat --json --iface "${PRIMARY_IFACE}" 2>/dev/null)

MONTH_BYTES=$(echo "${VNSTAT_JSON}" | jq '
    .interfaces[0].traffic.month
    | sort_by(.date.year, .date.month)
    | last
    | (.rx + .tx)
')

if [[ -z "${MONTH_BYTES}" || "${MONTH_BYTES}" == "null" ]]; then
    echo "ERROR: Could not parse vnstat JSON. Is vnstat collecting data for ${PRIMARY_IFACE}?" >&2
    exit 1
fi

MONTH_MIB=$(( MONTH_BYTES / 1024 / 1024 ))

echo "$(date -Iseconds) [bandwidth] iface=${PRIMARY_IFACE} usage=${MONTH_MIB}MiB threshold=${BANDWIDTH_THRESHOLD_MB}MiB"

# ---------------------------------------------------------------------------
# Alert if threshold exceeded
# ---------------------------------------------------------------------------
if (( MONTH_MIB >= BANDWIDTH_THRESHOLD_MB )); then
    HOST=$(hostname -s)
    MESSAGE=$(printf '*[Vaultwarden / %s] Bandwidth Warning*\nMonthly traffic: *%s MiB* (threshold: %s MiB, limit: ~953 MiB = 1 GB).\nInterface: `%s`\nConsider pausing non-essential services to stay within the GCE free tier.' \
        "${HOST}" "${MONTH_MIB}" "${BANDWIDTH_THRESHOLD_MB}" "${PRIMARY_IFACE}")

    curl -s -X POST "${WEBHOOK_URL}" \
        -H "Content-Type: application/json" \
        -d "$(jq -n --arg text "${MESSAGE}" '{"text": $text}')"

    echo "$(date -Iseconds) [bandwidth] Alert sent."
fi
