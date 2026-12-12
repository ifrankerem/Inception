FROM debian:bookworm

# /var/www/html is removed so its default page is not copied into the WordPress volume
RUN apt-get update \
	&& apt-get install -y --no-install-recommends nginx openssl gettext-base \
	&& rm -rf /var/lib/apt/lists/* /etc/nginx/sites-enabled/default /var/www/html

COPY conf/inception.conf.template /etc/nginx/inception.conf.template
COPY tools/entrypoint.sh /usr/local/bin/entrypoint.sh

EXPOSE 443
ENTRYPOINT ["sh", "/usr/local/bin/entrypoint.sh"]
