#!/usr/bin/env bash
set -euo pipefail

# Ganti dengan IP PRIVATE VPS 2 setelah VPS tersedia.
VPS2_PRIVATE_IP="GANTI_IP_PRIVATE_VPS2"

if [[ "$VPS2_PRIVATE_IP" == "GANTI_IP_PRIVATE_VPS2" ]]; then
    echo "ERROR: Isi VPS2_PRIVATE_IP terlebih dahulu."
    exit 1
fi

if [[ $EUID -ne 0 ]]; then
    echo "Jalankan dengan sudo."
    exit 1
fi

apt-get update
apt-get install -y nfs-common

mkdir -p /srv/atk-mart/storage-app

# NFSv4.2: VPS 2 mengekspor storage-app sebagai root export.
FSTAB_LINE="${VPS2_PRIVATE_IP}:/ /srv/atk-mart/storage-app nfs4 rw,_netdev,vers=4.2,hard,timeo=600,retrans=2 0 0"

touch /etc/fstab
grep -Fq "$FSTAB_LINE" /etc/fstab || echo "$FSTAB_LINE" >> /etc/fstab

mount /srv/atk-mart/storage-app

if ! mountpoint -q /srv/atk-mart/storage-app; then
    echo "ERROR: NFS belum berhasil ter-mount."
    exit 1
fi

echo "NFS Client VPS 3 siap."
df -h /srv/atk-mart/storage-app
