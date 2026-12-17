#!/usr/bin/env bash
# Asks for the Grozi database password and writes it into the site's .env. The password is typed
# here, on the server, so it never goes through a chat or a command line.
#
#   bash set-db-password.sh <site-folder-name>
set -euo pipefail
SITE="${1:?site folder name}"
ENV="$HOME/domains/$SITE/deployment/shared/.env"
[ -f "$ENV" ] || { echo "No .env at $ENV" >&2; exit 1; }

DBUSER=$(grep "^DB_USERNAME=" "$ENV" | cut -d= -f2-)
read -r -s -p "Database password for $DBUSER: " PW; echo
[ -n "$PW" ] || { echo "Nothing typed; nothing changed." >&2; exit 1; }

# Only plain characters are accepted, so nothing has to be escaped in the .env file (quotes, dollar
# signs, backslashes and spaces all have special meanings there). Letters, digits and these are fine:
#   ! @ # % ^ * _ . , : + = ~ -
if ! printf '%s' "$PW" | grep -Eq '^[A-Za-z0-9!@#%^*_.,:+=~-]+$'; then
  echo "That password has a character this script does not accept (a quote, dollar sign, backslash, space or similar)." >&2
  echo "Change the database password in hPanel to one made of letters, digits and ! @ # % ^ * _ . , : + = ~ - and run this again." >&2
  exit 1
fi
ESC="$PW" awk 'BEGIN{FS=OFS="="}
     $1=="DB_PASSWORD"{ print "DB_PASSWORD=\"" ENVIRON["ESC"] "\""; next }
     {print}' "$ENV" > "$ENV.tmp"
chmod 600 "$ENV.tmp"; mv "$ENV.tmp" "$ENV"
unset PW
echo "Saved. Checking that the database accepts it..."
PHP=/opt/alt/php84/usr/bin/php
cd "$HOME/domains/$SITE/repository/laravel-backend"
"$PHP" artisan config:clear >/dev/null 2>&1 || true
if "$PHP" artisan db:show --database=mysql >/dev/null 2>&1; then echo "Database connection works."; else echo "The database did not accept that password (or cannot be reached). Run this again with the right one."; exit 1; fi
