#!/usr/bin/env bash
# Gets a free HTTPS certificate for the Grocery hostnames and switches its nginx site to HTTPS.
# Run as root ON the VPS after release-grocery.sh:   BASE_HOST=46-202-164-8.sslip.io bash enable-https.sh
#
# HTTP/2 is deliberately not enabled: in nginx 1.24 it is a per-socket setting, so turning it on here
# would also switch every other site on port 443 to HTTP/2.
#
# The certificate is asked for with certbot's "webroot" method, which never edits nginx files, and
# is stored under its own name ("grocery"). Only /etc/nginx/sites-available/grocery is rewritten.
set -euo pipefail
BASE_HOST="${BASE_HOST:?Set BASE_HOST}"
WEB_HOST="grocery.${BASE_HOST}"; API_HOST="grocery-api.${BASE_HOST}"
ROOT=/var/www/grocery; WEB_PORT="${WEB_PORT:-3020}"; RUN_DIR=/run/grocery
EMAIL_ARG="${CERT_EMAIL:+--email $CERT_EMAIL}"; [ -z "${CERT_EMAIL:-}" ] && EMAIL_ARG="--register-unsafely-without-email"

certbot certonly --webroot -w "$ROOT/acme" --cert-name grocery -d "$WEB_HOST" -d "$API_HOST" \
  --non-interactive --agree-tos $EMAIL_ARG

CERT=/etc/letsencrypt/live/grocery
cat > /etc/nginx/sites-available/grocery <<EOF
# Grocery app (HTTPS). Written by enable-https.sh; nothing else in nginx is edited.
server {
    listen 80;
    listen [::]:80;
    server_name ${WEB_HOST} ${API_HOST};
    location /.well-known/acme-challenge/ { root ${ROOT}/acme; }
    location / { return 301 https://\$host\$request_uri; }
}
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    server_name ${WEB_HOST};
    ssl_certificate ${CERT}/fullchain.pem;
    ssl_certificate_key ${CERT}/privkey.pem;
    client_max_body_size 20m;
    add_header X-Content-Type-Options nosniff always;
    location / {
        proxy_pass http://127.0.0.1:${WEB_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    server_name ${API_HOST};
    ssl_certificate ${CERT}/fullchain.pem;
    ssl_certificate_key ${CERT}/privkey.pem;
    root ${ROOT}/backend/public;
    index index.php;
    charset utf-8;
    client_max_body_size 20m;
    add_header X-Content-Type-Options nosniff always;
    location / { try_files \$uri \$uri/ /index.php?\$query_string; }
    location ~ \.php\$ {
        fastcgi_pass unix:${RUN_DIR}/fpm.sock;
        fastcgi_param SCRIPT_FILENAME \$realpath_root\$fastcgi_script_name;
        include fastcgi_params;
        fastcgi_hide_header X-Powered-By;
    }
    location ~ /\.(?!well-known).* { deny all; }
}
EOF
nginx -t
systemctl reload nginx
echo "HTTPS is on: https://${WEB_HOST}  and  https://${API_HOST}"
