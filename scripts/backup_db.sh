#!/usr/bin/env bash
# Backs up a PostgreSQL database that runs in a Docker Compose service.
# Creates a gzip-compressed SQL dump, verifies it, and deletes backups older than KEEP days.
#
# Usage: backup_db.sh [-f COMPOSE_FILE] [-s SERVICE] [-u DB_USER] [-d DB_NAME] [-o OUT_DIR] [-k KEEP_DAYS]
# Defaults match the device-config-registry project:
#   -f docker-compose.yml  -s db  -u registry  -d registry  -o ./backups  -k 7
#
# Restore:  gunzip -c backups/FILE.sql.gz | docker compose exec -T db psql -U registry -d registry
#
# Exit codes: 0 backup created | 1 backup failed | 3 bad usage
set -euo pipefail

COMPOSE_FILE="docker-compose.yml"
SERVICE="db"
DB_USER="registry"
DB_NAME="registry"
OUT_DIR="./backups"
KEEP_DAYS=7

usage() {
  sed -n '2,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

while getopts "f:s:u:d:o:k:h" opt; do
  case "$opt" in
    f) COMPOSE_FILE="$OPTARG" ;;
    s) SERVICE="$OPTARG" ;;
    u) DB_USER="$OPTARG" ;;
    d) DB_NAME="$OPTARG" ;;
    o) OUT_DIR="$OPTARG" ;;
    k) KEEP_DAYS="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 3 ;;
  esac
done

if ! [[ "$KEEP_DAYS" =~ ^[0-9]+$ ]]; then
  echo "error: -k must be a non-negative integer" >&2
  exit 3
fi

mkdir -p "$OUT_DIR"
stamp=$(date -u +%Y%m%dT%H%M%SZ)
target="$OUT_DIR/${DB_NAME}_${stamp}.sql.gz"
partial="$target.partial"

fail() {
  echo "backup FAILED: $1" >&2
  rm -f "$partial"
  exit 1
}

# pipefail makes the whole pipeline fail if pg_dump fails
docker compose -f "$COMPOSE_FILE" exec -T "$SERVICE" pg_dump -U "$DB_USER" -d "$DB_NAME" --no-owner \
  | gzip > "$partial" || fail "pg_dump did not finish (is the '$SERVICE' service running?)"

gzip -t "$partial" || fail "the archive is corrupted"

# A real dump starts with a header comment; an empty or error output does not
header=$(gzip -dc "$partial" | head -n 20 || true)
if ! grep -q "PostgreSQL database dump" <<<"$header"; then
  fail "the file does not look like a PostgreSQL dump"
fi

mv "$partial" "$target"
chmod 600 "$target"
echo "backup OK: $target ($(du -h "$target" | cut -f1))"

# Retention: remove old backups of this database
deleted=$(find "$OUT_DIR" -maxdepth 1 -type f -name "${DB_NAME}_*.sql.gz" -mtime +"$KEEP_DAYS" -print -delete | wc -l)
echo "removed $deleted backup(s) older than $KEEP_DAYS days"
