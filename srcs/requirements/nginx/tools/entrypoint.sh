#!/bin/sh

set -eu

if [ ! -f /etc/nginx/ssl/inception.crt ]
then
        mkdir -p /etc/nginx/ssl
        openssl req -x509 -nodes -newkey rsa:2048 -days 365 -keyout /etc/nginx/ssl/inception.key \
        -out /etc/nginx/ssl/inception.crt -subj "/CN=${DOMAIN_NAME}" 
fi

envsubst ' ${DOMAIN_NAME} ${WP_PORT}' <  /etc/nginx/inception.conf.template > /etc/nginx/conf.d/inception.conf

exec nginx -g 'daemon off;'