#!/bin/sh

set -eu

WP_PATH=/var/www/html
URL="https://${DOMAIN_NAME}"
DB_NAME="${MYSQL_DATABASE}"
DB_USER="${MYSQL_USER}"
DB_PASS=$(cat /run/secrets/db_password)
DB_HOST="mariadb:${DB_PORT}"
. /run/secrets/credentials

sed -i "s|^listen = .*|listen = ${WP_PORT}|" /etc/php/8.2/fpm/pool.d/www.conf

if [ ! -f $WP_PATH/wp-load.php ]
then
	wp core download --path="$WP_PATH" --allow-root
fi

if [ ! -f $WP_PATH/wp-config.php ]
then
	wp config create --path="$WP_PATH" --allow-root --dbname="$DB_NAME" \
	--dbuser="$DB_USER" --dbpass="$DB_PASS" --dbhost="$DB_HOST"
fi

wp config set DB_HOST "$DB_HOST" --path="$WP_PATH" --allow-root

if ! wp core is-installed --path="$WP_PATH" --allow-root
then
	wp core install --path="$WP_PATH" --allow-root --url="$URL" --title="$WP_TITLE" \
	--admin_user="$WP_ADMIN_USER" --admin_password="$WP_ADMIN_PASSWORD" --admin_email="$WP_ADMIN_EMAIL" --skip-email
fi

if ! wp user get "$WP_USER" --path="$WP_PATH" --allow-root > /dev/null
then
	wp user create "$WP_USER" "$WP_USER_EMAIL" --role=author --user_pass="$WP_USER_PASSWORD" --path="$WP_PATH" --allow-root
fi

chown -R www-data:www-data "$WP_PATH"

exec php-fpm8.2 -F
