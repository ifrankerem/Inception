#!/bin/sh

set -eu

DB_PASSWORD=$(cat /run/secrets/db_password)
DB_ROOT_PASSWORD=$(cat /run/secrets/db_root_password)

# host klasoru bagli volume root sahipli gelebilir, mariadbd yazabilsin
chown -R mysql:mysql /var/lib/mysql

if [ ! -d /var/lib/mysql/mysql ]; # kurulu mu kontrolu
then
mariadb-install-db --user=mysql --datadir=/var/lib/mysql --skip-test-db
	

#SQL i sunucuyu aga acmadan calistirmak socket port acmaz SQL i stdin den okur
mariadbd --user=mysql --bootstrap <<EOF

FLUSH PRIVILEGES;
CREATE DATABASE IF NOT EXISTS ${MYSQL_DATABASE};
CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${DB_PASSWORD}';
GRANT ALL PRIVILEGES ON ${MYSQL_DATABASE}.* TO '${MYSQL_USER}'@'%';
ALTER USER 'root'@'localhost' IDENTIFIED BY '${DB_ROOT_PASSWORD}';
EOF

fi

exec mariadbd --user=mysql --bind-address=0.0.0.0 --port="${DB_PORT}"  # #varsayilan debian ayari 127.0.0.1 diger containerlar ile iletisim kurmamzi gerkecek o yuzdne 0.0.0.0 verdik
