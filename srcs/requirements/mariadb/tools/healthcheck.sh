#!/bin/sh
mariadb-admin -u"$MYSQL_USER" -p"$(cat /run/secrets/db_password)" ping
