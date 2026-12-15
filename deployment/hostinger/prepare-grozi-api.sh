#!/usr/bin/env bash
# Puts a Grozi backend release on a Hostinger shared-hosting PHP site, inside that site's own folder.
#
#   [APP_NAME="Their Store" DB_NAME=... DB_USER=...] bash prepare-grozi-api.sh <site-folder-name> <release-id> <backend.tar.gz> <https://api-address> [<https://website-address>]
#
# Layout (the same as the shop's API uses, so nothing here is new to the account):
#   ~/domains/<site>/public_html                      the document root: Laravel's public files + a small index.php
#   ~/domains/<site>/repository/laravel-backend       a link to the live release
#   ~/domains/<site>/deployment/releases/<id>         each release, kept for rollback
#   ~/domains/<site>/deployment/shared/{.env,storage} settings and uploads, kept between releases
#
# It never touches another site: it refuses the account's other sites by name, and every path it
# writes starts with ~/domains/<site>/. The database password is NOT written here (see set-db-password.sh).
set -euo pipefail

SITE="${1:?site folder name}"; ID="${2:?release id}"; TARBALL="${3:?backend tarball}"; API_URL="${4:?https address of the API}"
WEBSITE_URL="${5:-}"

case "$SITE" in
  api.rentalmoney.in|rentalmoney.in|admin.inayainfotech.com|inayainfotech.com|divinewall.in)
    echo "STOP: $SITE is not Grozi's site." >&2; exit 1 ;;
esac

# The default command-line PHP (8.3) has proc_open switched off, which composer and artisan need; the 8.4
# build allows it. This is also what the account's other API deploys use.
PHP=/opt/alt/php84/usr/bin/php
G="$HOME/domains/$SITE"
[ -d "$G/public_html" ] || { echo "STOP: $G/public_html does not exist (create the site in hPanel first)." >&2; exit 1; }
R="$G/deployment/releases/$ID"
SHARED="$G/deployment/shared"

echo "== folders"
mkdir -p "$R" "$SHARED/storage/app/public" "$SHARED/storage/framework/cache" "$SHARED/storage/framework/sessions" \
         "$SHARED/storage/framework/views" "$SHARED/storage/logs" "$G/repository"
tar -xzf "$TARBALL" -C "$R"

echo "== settings (.env, made once; the database password stays empty until set-db-password.sh)"
if [ ! -f "$SHARED/.env" ]; then
  umask 077
  cat > "$SHARED/.env" <<EOF
APP_NAME="${APP_NAME:-Grozi}"
APP_ENV=production
APP_KEY=
APP_DEBUG=false
APP_URL=${API_URL}
LOG_CHANNEL=stack
LOG_STACK=single
LOG_LEVEL=warning
DB_CONNECTION=mysql
DB_HOST=localhost
DB_PORT=3306
DB_DATABASE=${DB_NAME:-u931810717_grozi_app}
DB_USERNAME=${DB_USER:-u931810717_grozi_user}
DB_PASSWORD=
SESSION_DRIVER=database
SESSION_LIFETIME=120
QUEUE_CONNECTION=sync
CACHE_STORE=database
BROADCAST_CONNECTION=log
FILESYSTEM_DISK=local
STORAGE_DRIVER=local
FRONTEND_URLS=${WEBSITE_URL}
MAIL_MAILER=log
SMS_DRIVER=log
EOF
fi
chmod 600 "$SHARED/.env"
ln -sfn "$SHARED/.env" "$R/.env"
rm -rf "$R/storage"; ln -sfn "$SHARED/storage" "$R/storage"
mkdir -p "$R/bootstrap/cache"

echo "== packages (composer, at low priority so the other sites keep their speed)"
cd "$R"
nice -n 15 "$PHP" -d memory_limit=-1 /usr/local/bin/composer install --no-dev --optimize-autoloader --no-interaction 2>&1 | tail -3
grep -q '^APP_KEY=base64' "$SHARED/.env" || "$PHP" artisan key:generate --force

echo "== public files and the link to this release"
cp -a "$R/public/." "$G/public_html/"
cat > "$G/public_html/index.php" <<'PHP'
<?php

use Illuminate\Foundation\Application;
use Illuminate\Http\Request;

define('LARAVEL_START', microtime(true));

// Determine if the application is in maintenance mode...
if (file_exists($maintenance = __DIR__.'/../repository/laravel-backend/storage/framework/maintenance.php')) {
    require $maintenance;
}

// Register the Composer autoloader...
require __DIR__.'/../repository/laravel-backend/vendor/autoload.php';

// Bootstrap Laravel and handle the request...
/** @var Application $app */
$app = require_once __DIR__.'/../repository/laravel-backend/bootstrap/app.php';

$app->usePublicPath(__DIR__);
$app->handleRequest(Request::capture());
PHP
ln -sfn "$SHARED/storage/app/public" "$G/public_html/storage"
ln -sfn "$R" "$G/repository/laravel-backend.new" && mv -T "$G/repository/laravel-backend.new" "$G/repository/laravel-backend"

echo "Release $ID is in place at $G. Next: set the database password, then migrate."
