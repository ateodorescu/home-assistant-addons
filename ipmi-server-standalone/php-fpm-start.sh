#!/bin/sh
# Start php-fpm in the foreground (run by supervisord).
#
# As root, php-fpm hands its socket to www-data:nginx (mode 0660) so only the
# nginx workers can connect. As a non-root user (`docker run --user`), php-fpm
# cannot chown the socket and nginx runs as that same user, so the socket keeps
# the caller's owner. See listen.owner/listen.group in zz-docker.conf.
set -e
ulimit -c 0
if [ "$(id -u)" = "0" ]; then
    FPM_LISTEN_OWNER=www-data
    FPM_LISTEN_GROUP=nginx
else
    FPM_LISTEN_OWNER=
    FPM_LISTEN_GROUP=
fi
export FPM_LISTEN_OWNER FPM_LISTEN_GROUP
exec php-fpm
