#!/usr/bin/env bash
# Puts a new version of the Grocery app live. Run as root ON the VPS after setup-grocery.sh.
#
#   BASE_HOST=46-202-164-8.sslip.io bash release-grocery.sh <id> <backend.tar.gz> <web.tar.gz> [--seed]
#   Optional: LEGAL_NAME="Haatvia Food" and CONTACT_EMAIL=you@example.com set who the privacy policy speaks for.
#
# Builds beside the live version and switches at the end; the previous release is kept for rollback.
# Everything runs as the unprivileged "grocery" user inside /var/www/grocery.
set -euo pipefail

ID="${1:?release id}"; BACKEND_TAR="${2:?backend tarball}"; WEB_TAR="${3:?web tarball}"; SEED="${4:-}"
BASE_HOST="${BASE_HOST:?Set BASE_HOST}"
WEB_HOST="grocery.${BASE_HOST}"; API_HOST="grocery-api.${BASE_HOST}"
APP_USER=grocery; ROOT=/var/www/grocery; WEB_PORT="${WEB_PORT:-3020}"
[ -f "$ROOT/.created-by-grocery-setup" ] || { echo "Run setup-grocery.sh first." >&2; exit 1; }
as_app() { sudo -u "$APP_USER" -H env COMPOSER_HOME="$ROOT/.composer" npm_config_cache="$ROOT/.npm" "$@"; }

B="$ROOT/releases/$ID"; W="$ROOT/web-releases/$ID"
rm -rf "$B" "$W"; mkdir -p "$B" "$W"
tar -xzf "$BACKEND_TAR" -C "$B"; tar -xzf "$WEB_TAR" -C "$W"
chown -R "$APP_USER":"$APP_USER" "$B" "$W"

echo "== .env (made once, kept between releases)"
ENV_FILE="$ROOT/shared/.env"
if [ ! -f "$ENV_FILE" ]; then
  umask 077
  cat > "$ENV_FILE" <<EOF
APP_NAME="Haatvia Food"
APP_ENV=production
APP_KEY=
APP_DEBUG=false
APP_URL=https://${API_HOST}
LOG_CHANNEL=stack
LOG_STACK=single
LOG_LEVEL=warning
DB_CONNECTION=pgsql
DB_HOST=127.0.0.1
DB_PORT=5432
DB_DATABASE=grocery_app
DB_USERNAME=grocery_user
DB_PASSWORD=$(cat "$ROOT/shared/db.pass")
SESSION_DRIVER=database
SESSION_LIFETIME=120
QUEUE_CONNECTION=sync
CACHE_STORE=database
BROADCAST_CONNECTION=log
FILESYSTEM_DISK=local
STORAGE_DRIVER=local
FRONTEND_URLS=https://${WEB_HOST}
MAIL_MAILER=log
SMS_DRIVER=log
EOF
  chown "$APP_USER":"$APP_USER" "$ENV_FILE"; chmod 600 "$ENV_FILE"
fi
ln -sfn "$ENV_FILE" "$B/.env"
rm -rf "$B/storage"; ln -sfn "$ROOT/shared/storage" "$B/storage"
mkdir -p "$B/bootstrap/cache"; chown -R "$APP_USER":"$APP_USER" "$B/bootstrap"

echo "== Backend"
cd "$B"
as_app composer install --no-dev --optimize-autoloader --no-interaction
grep -q '^APP_KEY=base64' "$ENV_FILE" || as_app php artisan key:generate --force
as_app php artisan migrate --force
[ "$SEED" = "--seed" ] && as_app php artisan db:seed --class=StarterCatalogSeeder --force
as_app php artisan config:cache
as_app php artisan route:cache
as_app php artisan view:cache
ln -sfn "$ROOT/shared/storage/app/public" "$B/public/storage"
# nginx (www-data) may only walk to public/; everything else in the release stays private.
chmod -R o-rwx "$B"; chmod 711 "$B"; chmod -R o+rX "$B/public"
ln -sfn "$B" "$ROOT/backend.new" && mv -T "$ROOT/backend.new" "$ROOT/backend"
systemctl reload grocery-fpm.service

echo "== Website (built beside the live one, at low priority so other apps keep their speed)"
cd "$W"
rm -rf laravel-backend marketplace_app
as_app nice -n 15 npm ci --no-audit --no-fund
  as_app env NEXT_PUBLIC_API_URL="https://${API_HOST}/api/v1" NEXT_PUBLIC_SITE_URL="https://${WEB_HOST}" \
  NEXT_PUBLIC_LEGAL_NAME="${LEGAL_NAME:-Haatvia Food}" NEXT_PUBLIC_LEGAL_SITE="${WEB_HOST}" ${CONTACT_EMAIL:+NEXT_PUBLIC_LEGAL_EMAIL="$CONTACT_EMAIL"} \
  NODE_OPTIONS=--max-old-space-size=1536 nice -n 15 npm run build
ln -sfn "$W" "$ROOT/web.new" && mv -T "$ROOT/web.new" "$ROOT/web"
systemctl enable grocery-web.service >/dev/null 2>&1 || true
systemctl restart grocery-web.service

echo "== Health"
sleep 4
curl -fsS -o /dev/null "http://127.0.0.1:${WEB_PORT}/" && echo "   website answers"
curl -fsS -o /dev/null -H "Host: ${API_HOST}" "http://127.0.0.1/api/v1/products?limit=1" && echo "   API answers"

# Keep the last three releases for rollback.
for d in releases web-releases; do ls -1dt "$ROOT/$d"/*/ 2>/dev/null | tail -n +4 | xargs -r rm -rf; done
echo "Release $ID is live."
