#!/usr/bin/env bash
set -Eeuo pipefail

BACKEND_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_DIR="${BACKUP_DIR:-/var/backups/atk-mart}"
STORAGE_DIR="/srv/atk-mart/storage-app"
COMPOSE_FILE="$BACKEND_DIR/docker-compose.prod.vps2.yml"
ENV_FILE="$BACKEND_DIR/.env.production"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

if [[ ! -f "$ENV_FILE" ]]; then
    echo "ERROR: .env.production tidak ditemukan."
    exit 1
fi

if [[ ! -d "$STORAGE_DIR" ]]; then
    echo "ERROR: Direktori NFS storage tidak ditemukan."
    exit 1
fi

mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"

echo "Memulai backup database..."
docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" exec -T mysql sh -c \
  'MYSQL_PWD="$MYSQL_PASSWORD" mysqldump --single-transaction --routines --triggers --events -u"$MYSQL_USER" "$MYSQL_DATABASE"' \
  | gzip > "$BACKUP_DIR/database-$TIMESTAMP.sql.gz"

echo "Memulai backup file upload..."
tar -czf "$BACKUP_DIR/storage-$TIMESTAMP.tar.gz" -C /srv/atk-mart storage-app

echo "Menghapus backup lokal lebih dari 7 hari..."
find "$BACKUP_DIR" -type f -mtime +7 -delete

echo "Backup selesai:"
ls -lh "$BACKUP_DIR"
