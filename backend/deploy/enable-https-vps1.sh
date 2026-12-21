#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOMAIN="${1:-}"
EMAIL="${2:-}"
VPS2_PRIVATE_IP="${3:-}"
VPS3_PRIVATE_IP="${4:-}"

if [[ -z "$DOMAIN" || -z "$EMAIL" || -z "$VPS2_PRIVATE_IP" || -z "$VPS3_PRIVATE_IP" ]]; then
    echo "Penggunaan: sudo bash enable-https-vps1.sh domain-anda.com email@example.com IP_PRIVATE_VPS2 IP_PRIVATE_VPS3"
    exit 1
fi

if [[ $EUID -ne 0 ]]; then
    echo "Jalankan dengan sudo."
    exit 1
fi

if [[ ! -f /etc/nginx/sites-available/atk-mart ]]; then
    echo "ERROR: Jalankan setup-vps1.sh terlebih dahulu."
    exit 1
fi

certbot certonly --webroot \
    -w /var/www/certbot \
    -d "$DOMAIN" \
    --email "$EMAIL" \
    --agree-tos \
    --non-interactive

sed -e "s/DOMAIN_ATK_MART/$DOMAIN/g" \
    -e "s/GANTI_IP_PRIVATE_VPS2/$VPS2_PRIVATE_IP/g" \
    -e "s/GANTI_IP_PRIVATE_VPS3/$VPS3_PRIVATE_IP/g" \
    "$SCRIPT_DIR/nginx/atk-mart.conf.example" \
    > /etc/nginx/sites-available/atk-mart

nginx -t
systemctl reload nginx

echo "HTTPS aktif untuk $DOMAIN"
