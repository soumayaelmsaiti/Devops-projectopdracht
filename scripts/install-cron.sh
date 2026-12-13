#!/usr/bin/env bash
set -euo pipefail
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
set -a; source "$REPO_DIR/backup.env"; set +a

mkdir -p "$BACKUP_ROOT"
LOG="$BACKUP_ROOT/backup.log"

{
  crontab -l 2>/dev/null | grep -vF "$REPO_DIR/scripts/" || true
  echo "0 3 * * * $REPO_DIR/scripts/backup.sh >> $LOG 2>&1"
  echo "0 5 * * 0 $REPO_DIR/scripts/restore-test.sh >> $LOG 2>&1"
} | crontab -
crontab -l