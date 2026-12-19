#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ ! -f .env.production ]]; then
    echo "ERROR: File .env.production belum tersedia."
    exit 1
fi

if ! systemctl is-active --quiet nfs-kernel-server; then
    echo "ERROR: NFS Server belum aktif."
    exit 1
fi

if [[ ! -d /srv/atk-mart/storage-app/public || ! -d /srv/atk-mart/storage-app/private ]]; then
    echo "ERROR: Folder shared storage belum tersedia."
    exit 1
fi

docker compose --env-file .env.production \
    -f docker-compose.prod.vps2.yml up -d

echo "Docker Compose VPS 2 berhasil dijalankan."
