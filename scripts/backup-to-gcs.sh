#!/usr/bin/env bash
# =============================================================================
# scripts/backup-to-gcs.sh
#
# Backs up Vaultwarden data directory to Google Cloud Storage.
# Stops vaultwarden before archiving to ensure SQLite consistency,
# then restarts it immediately after archiving.
#
# Dependencies: docker, gsutil (google-cloud-cli)
#   See README Step 2 for installation instructions.
#
# Cron (daily at 3:00 AM):
#   0 3 * * * /home/YOUR_USER/vaultwarden-selfhost/scripts/backup-to-gcs.sh \
#             >> /home/YOUR_USER/vaultwarden-gcs-backup.log 2>&1
# =============================================================================

set -euo pipefail
umask 077  # Restrict temp file permissions to owner-only (600)

# ---------------------------------------------------------------------------
# Load GCS_BUCKET and GCS_BACKUP_RETENTION from .env (repo root)
# ---------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="${SCRIPT_DIR}/.."
ENV_FILE="${REPO_DIR}/.env"

if [[ -f "${ENV_FILE}" ]]; then
    GCS_BUCKET=$(grep -E '^GCS_BUCKET=' "${ENV_FILE}" | cut -d'=' -f2- || true)
    GCS_BACKUP_RETENTION=$(grep -E '^GCS_BACKUP_RETENTION=' "${ENV_FILE}" | cut -d'=' -f2- || true)
fi

GCS_BUCKET="${GCS_BUCKET:-}"
GCS_BACKUP_RETENTION="${GCS_BACKUP_RETENTION:-30}"

if [[ -z "${GCS_BUCKET}" ]]; then
    echo "ERROR: GCS_BUCKET is not set in ${ENV_FILE}" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Check dependencies
# ---------------------------------------------------------------------------
for cmd in docker gsutil; do
    if ! command -v "${cmd}" &>/dev/null; then
        echo "ERROR: '${cmd}' is not installed." >&2
        echo "  docker:  https://docs.docker.com/engine/install/debian/" >&2
        echo "  gsutil:  sudo apt install -y google-cloud-cli" >&2
        exit 1
    fi
done

# ---------------------------------------------------------------------------
# Create backup archive
# ---------------------------------------------------------------------------
BACKUP_NAME="vaultwarden-backup-$(date +%Y%m%d-%H%M%S).tar.gz"
BACKUP_PATH="/tmp/${BACKUP_NAME}"
GCS_PREFIX="gs://${GCS_BUCKET}/vaultwarden"

echo "$(date -Iseconds) [backup] Starting backup: ${BACKUP_NAME}"

# Guarantee restart even if tar or a later step fails
trap 'docker compose -f "${REPO_DIR}/docker-compose.yml" start vaultwarden' EXIT
# Stop vaultwarden for a consistent SQLite snapshot
docker compose -f "${REPO_DIR}/docker-compose.yml" stop vaultwarden
echo "$(date -Iseconds) [backup] vaultwarden stopped."

# Archive the data directory
tar -czf "${BACKUP_PATH}" -C "${REPO_DIR}" data/
tar -tzf "${BACKUP_PATH}" > /dev/null  # Verify archive integrity

# ---------------------------------------------------------------------------
# Upload to GCS
# ---------------------------------------------------------------------------
gsutil cp "${BACKUP_PATH}" "${GCS_PREFIX}/${BACKUP_NAME}"
rm -f "${BACKUP_PATH}"
echo "$(date -Iseconds) [backup] Uploaded: ${GCS_PREFIX}/${BACKUP_NAME}"

# ---------------------------------------------------------------------------
# Retention: keep the latest GCS_BACKUP_RETENTION backups, delete the rest.
# File names sort chronologically (YYYYMMDD-HHMMSS), so alphabetical = oldest first.
# ---------------------------------------------------------------------------
if (( GCS_BACKUP_RETENTION > 0 )); then
    BACKUP_LIST=$(gsutil ls "${GCS_PREFIX}/vaultwarden-backup-*.tar.gz" 2>/dev/null || true)
    TOTAL=$(echo "${BACKUP_LIST}" | grep -c 'gs://' || true)

    if (( TOTAL > GCS_BACKUP_RETENTION )); then
        DELETE_COUNT=$(( TOTAL - GCS_BACKUP_RETENTION ))
        echo "$(date -Iseconds) [backup] Deleting ${DELETE_COUNT} old backup(s) (keeping last ${GCS_BACKUP_RETENTION})."
        echo "${BACKUP_LIST}" | sort | head -n "${DELETE_COUNT}" | xargs -r gsutil rm
    fi
fi

echo "$(date -Iseconds) [backup] Done."
