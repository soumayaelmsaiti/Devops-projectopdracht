#!/usr/bin/env bash
set -euo pipefail
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
set -a; source "$REPO_DIR/backup.env"; set +a

RESTIC_IMAGE="restic/restic:0.17.3"
REPO="${1:-$BACKUP_ROOT/restic-repo}"
TARGET="$BACKUP_ROOT/restore-test"
TESTDB="restore-test-db"

restic() {
  docker run --rm --network host \
    -e RESTIC_PASSWORD -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY \
    -v "$BACKUP_ROOT:$BACKUP_ROOT" "$RESTIC_IMAGE" -r "$REPO" "$@"
}
# Leest de teruggezette (root-eigendom) bestanden via een root-container
asroot() {
  docker run --rm -v "$BACKUP_ROOT:$BACKUP_ROOT:ro" alpine:3.20 sh -c "$@"
}
cleanup() {
  docker rm -f "$TESTDB" >/dev/null 2>&1 || true
  docker run --rm -v "$BACKUP_ROOT:/b" alpine:3.20 rm -rf /b/restore-test
}
trap cleanup EXIT
cleanup

echo "Snapshot terugzetten uit $REPO"
restic restore latest --host zimaos --tag nightly --target "$TARGET"

for d in $DATA_DIRS; do
  n=$(asroot "find '$TARGET$d' -type f | wc -l")
  echo "  $d: $n bestanden"
  [ "$n" -gt 0 ] || { echo "FOUT: $d leeg"; exit 1; }
done
for v in $VOLUMES; do
  n=$(docker run --rm -v "$BACKUP_ROOT:$BACKUP_ROOT:ro" alpine:3.20 sh -c "find '$TARGET/volumes/$v' -type f | wc -l")
  live=$(docker run --rm -v "$v:/v:ro" alpine:3.20 sh -c "find /v -type f | wc -l")
  echo "  volume $v: hersteld=$n live=$live bestanden"
  if [ "$n" -eq 0 ] && [ "$live" -gt 0 ]; then echo "FOUT: volume $v mist in de backup"; exit 1; fi
done

DUMP="$(asroot "find '$TARGET' -name 'db-*.sql.gz' | sort | tail -1")"
[ -n "$DUMP" ] || { echo "FOUT: geen dump"; exit 1; }
echo "  databasedump: $DUMP"
docker run -d --name "$TESTDB" -e MARIADB_ROOT_PASSWORD=test mariadb:11.4.4 >/dev/null
for i in $(seq 1 60); do
  [ "$(docker logs "$TESTDB" 2>&1 | grep -c 'ready for connections')" -ge 2 ] && break
  [ "$i" -eq 60 ] && { echo "FOUT: testdatabase start niet"; exit 1; }
  sleep 2
done
docker run --rm -v "$BACKUP_ROOT:$BACKUP_ROOT:ro" alpine:3.20 cat "$DUMP" | gunzip -c | docker exec -i "$TESTDB" mariadb -uroot -ptest

live() { docker exec -i "$DB_CONTAINER" sh -c 'exec mariadb -uroot -p"${MARIADB_ROOT_PASSWORD:-$MYSQL_ROOT_PASSWORD}" -N'; }
test_() { docker exec -i "$TESTDB" mariadb -uroot -ptest -N; }
Q="SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$DB_NAME';"
l=$(echo "$Q" | live); t=$(echo "$Q" | test_)
echo "  tabellen: live=$l hersteld=$t"
[ "$l" = "$t" ] && [ "$t" -gt 0 ] || { echo "FOUT: tabellen verschillen"; exit 1; }
echo "RESTORE-TEST GESLAAGD"