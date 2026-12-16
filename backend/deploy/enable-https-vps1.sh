#!/usr/bin/env bash
set -euo pipefail

DOMAIN="${1:-}"
EMAIL="${2:-}"

if [[ -z "$DOMAIN" || -z "$EMAIL" ]]; then
    echo "Penggunaan: sudo bash enable-https-vps1.sh domain-anda.com email@example.com"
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

sed "s/DOMAIN_ATK_MART/$DOMAIN/g" \
    deploy/nginx/atk-mart.conf.example \
    > /etc/nginx/sites-available/atk-mart

nginx -t
systemctl reload nginx

echo "HTTPS aktif untuk $DOMAIN"
