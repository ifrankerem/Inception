FROM debian:bookworm

RUN apt-get update && apt-get install -y nginx openssl gettext-base && rm /etc/nginx/sites-enabled/default

COPY conf/inception.conf.template /etc/nginx/inception.conf.template

COPY tools/entrypoint.sh /usr/local/bin/entrypoint.sh

ENTRYPOINT ["sh", "/usr/local/bin/entrypoint.sh"]