#!/usr/bin/env bash
set -euo pipefail

TIMESTAMP=$(date +"%Y-%m-%d_%H-%M")
LOCAL_DIR="/DATA/backups/local/$TIMESTAMP"
EXT_DIR="/DATA/backups/external-encrypted"
PASSPHRASE_FILE="/DATA/.backup_passphrase"

mkdir -p "$LOCAL_DIR" "$EXT_DIR"

# Database-dump van notes-db maken
set -a && source /DATA/projectDevops/Devops-projectopdracht/.env && set +a && docker exec -e MYSQL_PWD="$APP_DB_ROOT_PASSWORD" notes-db mariadb-dump -u root --all-databases > "$LOCAL_DIR/notes-db.sql"

# Volume-/configuratiemap inpakken
tar -czf "$LOCAL_DIR/volumes.tar.gz" -C /DATA tailscale

# Versleutelde kopie maken in externe backupmap
docker run --rm -v /DATA/backups:/backups -v /DATA/.backup_passphrase:/run/secret:ro alpine:3.20 sh -c "apk add --no-cache gnupg >/dev/null && tar -czf - -C "/backups/local/$TIMESTAMP" . | gpg --batch --yes --passphrase-file /run/secret -c -o "/backups/external-encrypted/backup_${TIMESTAMP}.tar.gz.gpg""

# Lokale backups ouder dan 7 dagen opruimen
find /DATA/backups/local -mindepth 1 -maxdepth 1 -type d -mtime +7 -exec rm -rf {} +