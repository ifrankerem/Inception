#!/bin/sh
# First start: download, configure and install WordPress with its two users.
# Every start: apply WP_PORT and DB_PORT from .env. Then run php-fpm as PID 1.
set -eu

DB_PASSWORD=$(cat /run/secrets/db_password)
. /run/secrets/credentials    # WP_ADMIN_PASSWORD, WP_USER_PASSWORD
wp() { command wp --allow-root --path=/var/www/html "$@"; }

# php-fpm listens on the network for nginx instead of a local socket
sed -i "s|^listen = .*|listen = ${WP_PORT}|" /etc/php/8.2/fpm/pool.d/www.conf

[ -f wp-load.php ] || wp core download
[ -f wp-config.php ] || wp config create --skip-check \
	--dbname="${MYSQL_DATABASE}" --dbuser="${MYSQL_USER}" --dbpass="${DB_PASSWORD}" \
	--dbhost="mariadb:${DB_PORT}"
wp config set DB_HOST "mariadb:${DB_PORT}"

if ! wp core is-installed; then
	wp core install --skip-email --url="https://${DOMAIN_NAME}" --title="${WP_TITLE}" \
		--admin_user="${WP_ADMIN_USER}" --admin_password="${WP_ADMIN_PASSWORD}" \
		--admin_email="${WP_ADMIN_EMAIL}"
fi
wp user get "${WP_USER}" > /dev/null 2>&1 || wp user create "${WP_USER}" "${WP_USER_EMAIL}" \
	--role=author --user_pass="${WP_USER_PASSWORD}"

chown -R www-data:www-data /var/www/html

# -F: stay in the foreground; exec: php-fpm becomes PID 1
exec php-fpm8.2 -F
