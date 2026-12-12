#!/bin/sh

set -eu

DB_PASSWORD=$(cat /run/secrets/db_password)
DB_ROOT_PASSWORD=$(cat /run/secrets/db_root_password)

chown -R mysql:mysql /var/lib/mysql

if [ ! -d /var/lib/mysql/mysql ];
then
mariadb-install-db --user=mysql --datadir=/var/lib/mysql --skip-test-db

mariadbd --user=mysql --bootstrap <<EOF

FLUSH PRIVILEGES;
CREATE DATABASE IF NOT EXISTS ${MYSQL_DATABASE};
CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${DB_PASSWORD}';
GRANT ALL PRIVILEGES ON ${MYSQL_DATABASE}.* TO '${MYSQL_USER}'@'%';
ALTER USER 'root'@'localhost' IDENTIFIED BY '${DB_ROOT_PASSWORD}';
EOF

fi

exec mariadbd --user=mysql --bind-address=0.0.0.0 --port="${DB_PORT}"
