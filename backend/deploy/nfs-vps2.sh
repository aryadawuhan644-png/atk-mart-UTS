#!/usr/bin/env bash
set -euo pipefail

# Ganti dengan IP PRIVATE VPS 3 setelah VPS tersedia.
VPS3_PRIVATE_IP="GANTI_IP_PRIVATE_VPS3"

if [[ "$VPS3_PRIVATE_IP" == "GANTI_IP_PRIVATE_VPS3" ]]; then
    echo "ERROR: Isi VPS3_PRIVATE_IP terlebih dahulu."
    exit 1
fi

if [[ $EUID -ne 0 ]]; then
    echo "Jalankan dengan sudo."
    exit 1
fi

apt-get update
apt-get install -y nfs-kernel-server

# Folder bersama untuk upload publik dan privat.
mkdir -p /srv/atk-mart/storage-app/public
mkdir -p /srv/atk-mart/storage-app/private

# PHP-FPM dan worker Laravel berjalan sebagai www-data (UID/GID 33).
chown -R 33:33 /srv/atk-mart/storage-app
chmod 2775 /srv/atk-mart/storage-app
chmod 2775 /srv/atk-mart/storage-app/public
chmod 2775 /srv/atk-mart/storage-app/private

# Hanya VPS 3 yang diizinkan mengakses NFS.
EXPORT_LINE="/srv/atk-mart/storage-app ${VPS3_PRIVATE_IP}(rw,sync,no_subtree_check,root_squash,fsid=0)"

touch /etc/exports
grep -Fq "$EXPORT_LINE" /etc/exports || echo "$EXPORT_LINE" >> /etc/exports

exportfs -ra
systemctl enable --now nfs-kernel-server

# Jika UFW aktif, izinkan hanya IP private VPS 3.
if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
    ufw allow from "$VPS3_PRIVATE_IP" to any port 2049 proto tcp
fi

echo "NFS Server VPS 2 siap."
exportfs -v
