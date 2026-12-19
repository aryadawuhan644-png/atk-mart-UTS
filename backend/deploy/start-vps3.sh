#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

STORAGE="/srv/atk-mart/storage-app"

if [[ ! -f .env.production ]]; then
    echo "ERROR: File .env.production belum tersedia."
    exit 1
fi

if ! mountpoint -q "$STORAGE"; then
    echo "ERROR: Shared storage belum ter-mount."
    echo "Jalankan konfigurasi NFS VPS 3 terlebih dahulu."
    exit 1
fi

FS_TYPE="$(findmnt -n -o FSTYPE --target "$STORAGE")"

if [[ "$FS_TYPE" != "nfs4" && "$FS_TYPE" != "nfs" ]]; then
    echo "ERROR: Filesystem bukan NFS: $FS_TYPE"
    exit 1
fi

docker compose --env-file .env.production \
    -f docker-compose.prod.vps3.yml build app nginx

docker compose --env-file .env.production \
    -f docker-compose.prod.vps3.yml up -d --remove-orphans

docker compose --env-file .env.production \
    -f docker-compose.prod.vps3.yml exec -T app test -f /var/www/html/public/index.php

docker compose --env-file .env.production \
    -f docker-compose.prod.vps3.yml exec -T app php artisan optimize

echo "Docker Compose VPS 3 berhasil dijalankan."
