FROM debian:bookworm

RUN apt-get update && apt-get install -y mariadb-server && rm -rf /var/lib/mysql/*

RUN mkdir -p /run/mysqld && chown mysql:mysql /run/mysqld

COPY tools/entrypoint.sh /usr/local/bin/entrypoint.sh
COPY tools/healthcheck.sh /usr/local/bin/healthcheck.sh

ENTRYPOINT ["sh", "/usr/local/bin/entrypoint.sh"]
