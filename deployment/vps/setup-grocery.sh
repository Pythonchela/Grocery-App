#!/usr/bin/env bash
# One-time setup of the Grocery app on a VPS that already hosts other apps.
#
# Run as root ON the VPS:   BASE_HOST=46-202-164-8.sslip.io bash setup-grocery.sh
#
# Rules this script follows so it cannot disturb the other apps:
#   * It only CREATES things named "grocery": a system user, /var/www/grocery, one Postgres role
#     and database, one nginx site file, one cron file, two systemd units and its own PHP-FPM
#     process (its own socket, not a pool inside the shared php8.3-fpm service).
#   * It never edits, restarts or reloads anything that belongs to another app. The only shared
#     service it touches is nginx, and only with a graceful reload after `nginx -t` passes.
#   * Before creating anything it checks for collisions (name, folder, port, nginx host, database)
#     and stops if something is already there that this script did not make.
set -euo pipefail

BASE_HOST="${BASE_HOST:?Set BASE_HOST, e.g. 46-202-164-8.sslip.io}"
WEB_HOST="grocery.${BASE_HOST}"
API_HOST="grocery-api.${BASE_HOST}"
APP_USER=grocery
ROOT=/var/www/grocery
WEB_PORT="${WEB_PORT:-3020}"
DB_NAME=grocery_app
DB_USER=grocery_user
RUN_DIR=/run/grocery
NGINX_SITE=/etc/nginx/sites-available/grocery
MARK="$ROOT/.created-by-grocery-setup"

stop() { echo "STOP: $*" >&2; exit 1; }
pg() { sudo -u postgres psql -v ON_ERROR_STOP=1 -Atq "$@"; }

echo "== 1. Collision check"
if [ ! -f "$MARK" ]; then
  [ -e "$ROOT" ] && stop "$ROOT already exists and was not made by this script"
  id "$APP_USER" >/dev/null 2>&1 && stop "user '$APP_USER' already exists"
  [ -e "$NGINX_SITE" ] && stop "$NGINX_SITE already exists"
  [ -e /etc/grocery ] && stop "/etc/grocery already exists"
  ss -tln | grep -q ":${WEB_PORT} " && stop "port $WEB_PORT is already in use"
  grep -rqsE "server_name[^;]*(${WEB_HOST}|${API_HOST})" /etc/nginx/sites-enabled /etc/nginx/conf.d \
    && stop "an nginx site already answers to ${WEB_HOST} or ${API_HOST}"
  [ -n "$(pg -c "select 1 from pg_database where datname='${DB_NAME}'")" ] && stop "database ${DB_NAME} already exists"
  [ -n "$(pg -c "select 1 from pg_roles where rolname='${DB_USER}'")" ] && stop "database role ${DB_USER} already exists"
fi
echo "   no collisions"

echo "== 2. System user and folders"
id "$APP_USER" >/dev/null 2>&1 || useradd --system --home-dir "$ROOT" --shell /usr/sbin/nologin "$APP_USER"
mkdir -p "$ROOT"/{releases,web-releases,shared/storage/app/public,shared/storage/framework/{cache,sessions,views},shared/storage/logs,acme,.composer,.npm} /var/log/grocery /etc/grocery
touch "$MARK"
chown -R "$APP_USER":"$APP_USER" "$ROOT" /var/log/grocery
# Private by default; nginx (www-data) may only walk down to the public folders.
chmod 750 "$ROOT"; chmod 711 "$ROOT" "$ROOT/releases" "$ROOT/shared" "$ROOT/shared/storage" "$ROOT/shared/storage/app"
chmod 755 "$ROOT/shared/storage/app/public" "$ROOT/acme"

echo "== 3. Database (its own role, its own database, nobody else can connect)"
if [ ! -f "$ROOT/shared/db.pass" ]; then
  umask 077
  openssl rand -base64 33 | tr -d '/+=\n' | cut -c1-36 > "$ROOT/shared/db.pass"
  chown "$APP_USER":"$APP_USER" "$ROOT/shared/db.pass"
  PW="$(cat "$ROOT/shared/db.pass")"
  pg <<SQL
CREATE ROLE ${DB_USER} LOGIN PASSWORD '${PW}';
CREATE DATABASE ${DB_NAME} OWNER ${DB_USER};
REVOKE CONNECT ON DATABASE ${DB_NAME} FROM PUBLIC;
SQL
fi

echo "== 4. Own PHP-FPM process (the shared php8.3-fpm service is not touched)"
cat > /etc/grocery/php-fpm.conf <<EOF
[global]
pid = ${RUN_DIR}/fpm.pid
error_log = /var/log/grocery/php-fpm.log
daemonize = no

[grocery]
user = ${APP_USER}
group = ${APP_USER}
listen = ${RUN_DIR}/fpm.sock
listen.owner = www-data
listen.group = www-data
listen.mode = 0660
pm = dynamic
pm.max_children = 6
pm.start_servers = 2
pm.min_spare_servers = 1
pm.max_spare_servers = 3
pm.max_requests = 500
catch_workers_output = yes
php_admin_value[memory_limit] = 256M
php_admin_value[upload_max_filesize] = 20M
php_admin_value[post_max_size] = 22M
php_admin_value[open_basedir] = ${ROOT}:/tmp:/usr/share/php:/usr/share/zoneinfo:/dev/urandom:/etc/ssl:/etc/pki
php_admin_value[session.save_path] = ${ROOT}/shared/storage/framework/sessions
php_admin_value[sys_temp_dir] = /tmp
EOF
/usr/sbin/php-fpm8.3 -t --fpm-config /etc/grocery/php-fpm.conf
cat > /etc/systemd/system/grocery-fpm.service <<EOF
[Unit]
Description=Grocery app PHP-FPM (separate from other sites)
After=network.target

[Service]
Type=simple
RuntimeDirectory=grocery
RuntimeDirectoryMode=0755
ExecStart=/usr/sbin/php-fpm8.3 --nodaemonize --fpm-config /etc/grocery/php-fpm.conf
ExecReload=/bin/kill -USR2 \$MAINPID
Restart=on-failure
MemoryMax=768M

[Install]
WantedBy=multi-user.target
EOF

echo "== 5. Web service (Next.js on 127.0.0.1:${WEB_PORT} only)"
cat > /etc/systemd/system/grocery-web.service <<EOF
[Unit]
Description=Grocery app website (Next.js)
After=network.target

[Service]
User=${APP_USER}
Group=${APP_USER}
WorkingDirectory=${ROOT}/web
Environment=NODE_ENV=production
ExecStart=/usr/bin/node node_modules/next/dist/bin/next start -p ${WEB_PORT} -H 127.0.0.1
Restart=on-failure
MemoryMax=1G

[Install]
WantedBy=multi-user.target
EOF

echo "== 6. Scheduler (every minute, as the grocery user only)"
cat > /etc/cron.d/grocery <<EOF
* * * * * ${APP_USER} cd ${ROOT}/backend && /usr/bin/php artisan schedule:run >/dev/null 2>&1
EOF
chmod 644 /etc/cron.d/grocery

echo "== 7. nginx site (new file only; HTTP first, HTTPS is added by enable-https.sh)"
cat > "$NGINX_SITE" <<EOF
# Grocery app. Added by setup-grocery.sh; nothing else in nginx is edited.
server {
    listen 80;
    listen [::]:80;
    server_name ${WEB_HOST};
    location /.well-known/acme-challenge/ { root ${ROOT}/acme; }
    client_max_body_size 20m;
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
    listen 80;
    listen [::]:80;
    server_name ${API_HOST};
    root ${ROOT}/backend/public;
    index index.php;
    charset utf-8;
    client_max_body_size 20m;
    location /.well-known/acme-challenge/ { root ${ROOT}/acme; }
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
ln -sfn "$NGINX_SITE" /etc/nginx/sites-enabled/grocery

systemctl daemon-reload
systemctl enable --now grocery-fpm.service
nginx -t
systemctl reload nginx     # graceful: running connections of the other sites are not dropped

echo
echo "Setup finished. Next: release-grocery.sh, then enable-https.sh."
echo "Database password is in ${ROOT}/shared/db.pass (readable only by the grocery user)."
