#!/usr/bin/env bash
set -euo pipefail
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
set -a; source "$REPO_DIR/backup.env"; set +a

RESTIC_IMAGE="restic/restic:0.17.3"
STAGING="$BACKUP_ROOT/staging"
LOCAL_REPO="$BACKUP_ROOT/restic-repo"
STAMP="$(date +%Y%m%d-%H%M%S)"
log() { echo "[$(date '+%F %T')] $*"; }

VOL_ARGS=(); VOL_PATHS=()
for v in $VOLUMES; do VOL_ARGS+=(-v "$v:/volumes/$v:ro"); VOL_PATHS+=("/volumes/$v"); done

restic() {
  local repo="$1"; shift
  docker run --rm --network host \
    -e RESTIC_PASSWORD -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY \
    -v /DATA:/DATA:ro -v "$BACKUP_ROOT:$BACKUP_ROOT" "${VOL_ARGS[@]}" \
    "$RESTIC_IMAGE" -r "$repo" "$@"
}

mkdir -p "$STAGING"
log "Databasedump"
docker exec "$DB_CONTAINER" sh -c \
  'exec mariadb-dump --single-transaction --all-databases -uroot -p"${MARIADB_ROOT_PASSWORD:-$MYSQL_ROOT_PASSWORD}"' \
  | gzip > "$STAGING/db-$STAMP.sql.gz"
gzip -t "$STAGING/db-$STAMP.sql.gz"
[ "$(stat -c %s "$STAGING/db-$STAMP.sql.gz")"