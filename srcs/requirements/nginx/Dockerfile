FROM debian:bookworm

RUN apt-get update && apt-get install -y nginx openssl gettext-base && rm -rf /etc/nginx/sites-enabled/default /var/www/html

COPY conf/inception.conf.template /etc/nginx/inception.conf.template

COPY tools/entrypoint.sh /usr/local/bin/entrypoint.sh

ENTRYPOINT ["sh", "/usr/local/bin/entrypoint.sh"]