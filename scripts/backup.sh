#!/usr/bin/env bash
set -euo pipefail
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
set -a; source "$REPO_DIR/backup.env"; set +a
umask 077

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
trap 'rm -f "$STAGING"/db-*.sql.gz' EXIT
log "Databasedump"
docker exec "$DB_CONTAINER" sh -c \
  'exec mariadb-dump --single-transaction --all-databases -uroot -p"${MARIADB_ROOT_PASSWORD:-$MYSQL_ROOT_PASSWORD}"' \
  | gzip > "$STAGING/db-$STAMP.sql.gz"
gzip -t "$STAGING/db-$STAMP.sql.gz"
[ "$(stat -c %s "$STAGING/db-$STAMP.sql.gz")" -gt 1000 ] || { log "Dump te klein"; exit 1; }

REPOS=("$LOCAL_REPO")
[ -n "${RESTIC_REMOTE_REPO:-}" ] && REPOS+=("$RESTIC_REMOTE_REPO")

read -r -a DIRS <<< "$DATA_DIRS"
for repo in "${REPOS[@]}"; do
  log "Backup naar $repo"
  restic "$repo" cat config >/dev/null 2>&1 || restic "$repo" init
  restic "$repo" backup --host zimaos --tag nightly "$STAGING" "${DIRS[@]}" "${VOL_PATHS[@]}"
  restic "$repo" forget --host zimaos --tag nightly --keep-daily 7 --keep-weekly 4 --keep-monthly 6 --prune
  if [ "$(date +%u)" = "7" ]; then
    log "Integriteitscontrole $repo"
    restic "$repo" check
  fi
done

rm -f "$STAGING"/db-*.sql.gz
if [ -n "${KUMA_PUSH_URL:-}" ]; then curl -fsS "$KUMA_PUSH_URL" >/dev/null || true; fi
log "Klaar"