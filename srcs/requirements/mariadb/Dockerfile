FROM debian:bookworm

# The package ships a ready database in /var/lib/mysql. It is removed so the empty
# volume does not get a copy of it, and the entrypoint's first-start setup runs.
RUN apt-get update \
	&& apt-get install -y --no-install-recommends mariadb-server \
	&& rm -rf /var/lib/apt/lists/* /var/lib/mysql/* \
	&& mkdir -p /run/mysqld && chown mysql:mysql /run/mysqld

COPY tools/entrypoint.sh /usr/local/bin/entrypoint.sh

EXPOSE 3306
ENTRYPOINT ["sh", "/usr/local/bin/entrypoint.sh"]
