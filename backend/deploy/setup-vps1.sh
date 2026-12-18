#!/usr/bin/env bash
set -euo pipefail

DOMAIN="${1:-}"

if [[ -z "$DOMAIN" ]]; then
    echo "Penggunaan: sudo bash setup-vps1.sh domain-anda.com"
    exit 1
fi

if [[ $EUID -ne 0 ]]; then
    echo "Jalankan dengan sudo."
    exit 1
fi

apt-get update
apt-get install -y nginx certbot

mkdir -p /var/www/certbot
mkdir -p /etc/nginx/sites-available /etc/nginx/sites-enabled

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

sed "s/DOMAIN_ATK_MART/$DOMAIN/g" \
    "$SCRIPT_DIR/nginx/atk-mart-http.conf.example" \
    > /etc/nginx/sites-available/atk-mart

ln -sfn /etc/nginx/sites-available/atk-mart \
    /etc/nginx/sites-enabled/atk-mart

rm -f /etc/nginx/sites-enabled/default

nginx -t
systemctl enable --now nginx
systemctl reload nginx

echo "HTTP bootstrap siap untuk $DOMAIN"
