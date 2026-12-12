#!/bin/sh
# Make a self-signed TLS certificate once, fill the config from .env, run nginx as PID 1.
set -eu

if [ ! -f /etc/nginx/ssl/inception.crt ]; then
	mkdir -p /etc/nginx/ssl
	openssl req -x509 -nodes -newkey rsa:2048 -days 365 -subj "/CN=${DOMAIN_NAME}" \
		-keyout /etc/nginx/ssl/inception.key -out /etc/nginx/ssl/inception.crt 2> /dev/null
fi

# Only these variables are replaced; nginx's own $uri etc. stay as they are
envsubst '${DOMAIN_NAME} ${WP_PORT}' < /etc/nginx/inception.conf.template > /etc/nginx/conf.d/inception.conf

# daemon off: stay in the foreground; exec: nginx becomes PID 1
exec nginx -g 'daemon off;'
