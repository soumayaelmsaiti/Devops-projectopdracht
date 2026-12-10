#!/usr/bin/env bash
set -euo pipefail

TIMESTAMP=$(date +"%Y-%m-%d_%H-%M")
LOCAL_DIR="/DATA/backups/local/$TIMESTAMP"
EXT_DIR="/DATA/backups/external-encrypted"
PASSPHRASE_FILE="/DATA/.backup_passphrase"

mkdir -p "$LOCAL_DIR" "$EXT_DIR"

# Database-dump van notes-db maken
docker exec notes-db mariadb-dump --all-databases > "$LOCAL_DIR/notes-db.sql"

# Volume-/configuratiemap inpakken
tar -czf "$LOCAL_DIR/volumes.tar.gz" -C /DATA tailscale

# Versleutelde kopie maken in externe backupmap
tar -czf - -C "$LOCAL_DIR" . | gpg --batch --yes --passphrase-file "$PASSPHRASE_FILE" -c -o "$EXT_DIR/backup_${TIMESTAMP}.tar.gz.gpg"

# Lokale backups ouder dan 7 dagen opruimen
find /DATA/backups/local -mindepth 1 -maxdepth 1 -type d -mtime +7 -exec rm -rf {} +