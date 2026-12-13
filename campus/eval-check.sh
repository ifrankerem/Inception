#!/bin/sh
# Runs the evaluation sheet's command-line checks against the running stack.
# Inside the VM, after make:  sh ~/Inception/campus/eval-check.sh [repo folder]
# The repo folder defaults to ~/inception_eval. Browser steps (comment, page edit),
# the reboot and the port change stay manual; the "Persistence" lines are meant to
# be compared before and after the reboot.
cd "${1:-$HOME/inception_eval}" || exit 1
[ -f srcs/.env ] || { echo "srcs/.env missing: run make first"; exit 1; }

pass=0
fail=0
ok() { pass=$((pass + 1)); printf 'PASS  %s\n' "$1"; }
ko() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
info() { printf 'INFO  %s\n' "$1"; }
env_get() { sed -n "s/^$1=//p" srcs/.env | tail -n 1; }

DOMAIN=$(env_get DOMAIN_NAME)
DATA=$(env_get DATA_PATH)
DB=$(env_get MYSQL_DATABASE)
DBUSER=$(env_get MYSQL_USER)
DBPW=$(cat secrets/db_password.txt 2>/dev/null)
ROOTPW=$(cat secrets/db_root_password.txt 2>/dev/null)
code() { curl -k -s -o /dev/null --max-time 10 -w '%{http_code}' "$@"; }
sql() { docker exec -e MYSQL_PWD="$DBPW" mariadb mariadb -N -u "$DBUSER" "$DB" -e "$1" 2>/dev/null; }

# Right after the first make, WordPress is still downloading and installing itself
i=0
while docker exec wordpress cat /proc/1/cmdline 2>/dev/null | tr '\0' ' ' | grep -q '^sh ' && [ $i -lt 60 ]; do
	[ $i = 0 ] && echo "Waiting for WordPress to finish installing..."
	sleep 3
	i=$((i + 1))
done

echo "== Repository"
[ -f Makefile ] && ok "Makefile at the root" || ko "no Makefile at the root"
[ -d srcs ] && ok "srcs/ at the root" || ko "no srcs/ at the root"
if grep -rnE 'network: *host|links:|--link|tail -f|sleep infinity|while true' Makefile srcs >/dev/null; then
	ko "forbidden text found: grep -rnE 'network: *host|links:|--link|tail -f|sleep infinity|while true' Makefile srcs"
else
	ok "no network host, links, --link, tail -f, sleep infinity, while true"
fi
grep -q '^networks:' srcs/docker-compose.yml && ok "docker-compose.yml declares networks" || ko "no networks in docker-compose.yml"
for s in mariadb wordpress nginx; do
	from=$(grep -m 1 '^FROM' "srcs/requirements/$s/Dockerfile" 2>/dev/null)
	case $from in
	*:latest) ko "$s: $from (latest tag)" ;;
	"FROM debian:"* | "FROM alpine:"*) ok "$s: Dockerfile starts with $from" ;;
	*) ko "$s: Dockerfile missing or base is not debian/alpine ($from)" ;;
	esac
done
if git rev-parse >/dev/null 2>&1; then
	tracked=$(git ls-files | grep -E '(^|/)secrets/|(^|/)\.env$')
	[ -z "$tracked" ] && ok "no secrets/ or .env in git" || ko "in git: $tracked"
else
	info "not a git repository, git check skipped"
fi
for d in README.md USER_DOC.md DEV_DOC.md; do
	[ -s "$d" ] && ok "$d present" || ko "$d missing"
done
head -n 1 README.md 2>/dev/null | grep -q '^\*This project has been created as part of the 42 curriculum by' \
	&& ok "README first line is the italic 42 line" || ko "README first line is not the italic 42 line"

echo "== Containers"
for s in mariadb wordpress nginx; do
	if [ "$(docker inspect -f '{{.State.Running}}' "$s" 2>/dev/null)" != true ]; then
		ko "$s is not running"
		continue
	fi
	img=$(docker inspect -f '{{.Config.Image}}' "$s")
	case $img in
	"$s":latest) ko "$s: image $img uses latest" ;;
	"$s" | "$s":*) ok "$s: running, image $img" ;;
	*) ko "$s: image $img is not named after the service" ;;
	esac
	pid1=$(docker exec "$s" cat /proc/1/cmdline 2>/dev/null | tr '\0' ' ')
	case $pid1 in
	sh\ * | bash\ * | /bin/sh\ * | /bin/bash\ * | tail\ * | sleep\ *) ko "$s: PID 1 is $pid1" ;;
	*) ok "$s: PID 1 is $pid1" ;;
	esac
	info "$s: restart policy $(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$s")"
done

echo "== Ports and TLS"
for s in mariadb wordpress; do
	[ -z "$(docker port "$s" 2>/dev/null)" ] && ok "$s publishes no port" || ko "$s publishes: $(docker port "$s" | tr '\n' ' ')"
done
other=$(docker port nginx 2>/dev/null | grep -v '^443/tcp ')
[ -n "$(docker port nginx 443 2>/dev/null)" ] && [ -z "$other" ] && ok "nginx publishes only 443" || ko "nginx ports: $(docker port nginx | tr '\n' ' ')"
getent hosts "$DOMAIN" | grep -q '^127\.' && ok "$DOMAIN points to this machine" || ko "$DOMAIN is not in /etc/hosts"
curl -s -o /dev/null --max-time 5 "http://$DOMAIN"
rc=$?
[ "$rc" = 7 ] && ok "http://$DOMAIN (port 80) is refused" || ko "http://$DOMAIN answers or fails oddly (curl exit $rc)"
c=$(code "https://$DOMAIN")
[ "$c" = 200 ] && ok "https://$DOMAIN returns 200" || ko "https://$DOMAIN returns $c"
end=$(curl -k -s -L -o /dev/null --max-time 10 -w '%{url_effective}' "https://$DOMAIN")
case $end in *install.php*) ko "site redirects to the WordPress install page" ;; *) ok "no WordPress install page" ;; esac
c=$(code --tlsv1.2 --tls-max 1.2 "https://$DOMAIN")
[ "$c" = 200 ] && ok "TLS 1.2 accepted" || ko "TLS 1.2 not accepted ($c)"
c=$(code --tlsv1.3 "https://$DOMAIN")
[ "$c" = 200 ] && ok "TLS 1.3 accepted" || ko "TLS 1.3 not accepted ($c)"
c=$(code --tlsv1.1 --tls-max 1.1 "https://$DOMAIN")
[ "$c" = 000 ] && ok "TLS 1.1 refused" || ko "TLS 1.1 answered ($c)"

echo "== Network"
nets=""
for s in mariadb wordpress nginx; do
	n=$(docker inspect -f '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}' "$s" 2>/dev/null)
	nets="$nets$n
"
done
uniq_nets=$(printf '%s' "$nets" | sort -u | sed '/^$/d')
if [ "$(printf '%s\n' "$uniq_nets" | wc -l)" = 1 ] && [ "$uniq_nets" != "host " ] && [ -n "$uniq_nets" ]; then
	ok "all three containers on network $uniq_nets"
	docker network ls --format '{{.Name}}' | grep -qx "$(echo $uniq_nets)" && ok "docker network ls shows it" || ko "docker network ls does not show it"
else
	ko "containers are not on one shared network: $(printf '%s' "$nets" | tr '\n' '|')"
fi

echo "== Volumes"
for pair in mariadb:/var/lib/mysql wordpress:/var/www/html; do
	s=${pair%%:*}
	dest=${pair#*:}
	vol=$(docker inspect -f "{{range .Mounts}}{{if eq .Destination \"$dest\"}}{{.Type}} {{.Name}}{{end}}{{end}}" "$s" 2>/dev/null)
	case $vol in
	volume\ ?*)
		dev=$(docker volume inspect -f '{{.Options.device}}' "${vol#volume }")
		case $dev in
		/home/*/data/*) ok "$s: named volume ${vol#volume } stored in $dev" ;;
		*) ko "$s: volume ${vol#volume } device is '$dev', not /home/<login>/data/..." ;;
		esac
		;;
	*) ko "$s: $dest is not a named volume ($vol)" ;;
	esac
done
info "DATA_PATH in srcs/.env: $DATA"

echo "== MariaDB"
if docker exec mariadb mariadb -u root -e 'SELECT 1' >/dev/null 2>&1; then
	ko "root logs in WITHOUT a password"
else
	ok "root without a password is refused"
fi
[ "$(sql 'SELECT 1')" = 1 ] && ok "$DBUSER logs in with secrets/db_password.txt" || ko "$DBUSER cannot log in to $DB"
n=$(sql "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$DB'")
[ "${n:-0}" -gt 0 ] 2>/dev/null && ok "database $DB is not empty ($n tables)" || ko "database $DB is empty"
anon=$(docker exec -e MYSQL_PWD="$ROOTPW" mariadb mariadb -N -u root -e "SELECT COUNT(*) FROM mysql.user WHERE user=''" 2>/dev/null)
[ "$anon" = 0 ] && ok "no anonymous MariaDB users" || ko "anonymous MariaDB users: ${anon:-root login failed}"

echo "== WordPress"
admins=$(sql "SELECT u.user_login FROM wp_users u JOIN wp_usermeta m ON m.user_id=u.ID WHERE m.meta_key='wp_capabilities' AND m.meta_value LIKE '%administrator%'")
others=$(sql "SELECT u.user_login FROM wp_users u JOIN wp_usermeta m ON m.user_id=u.ID WHERE m.meta_key='wp_capabilities' AND m.meta_value NOT LIKE '%administrator%'")
[ -n "$admins" ] && ok "administrator: $(echo $admins)" || ko "no administrator found"
if [ -n "$admins" ]; then
	echo "$admins" | grep -qi admin && ko "administrator name contains 'admin'" || ok "administrator name has no 'admin'"
fi
[ -n "$others" ] && ok "second user: $(echo $others)" || ko "no second (non-admin) user"

echo "== Persistence (compare these lines before and after the reboot)"
info "comments: $(sql 'SELECT COUNT(*) FROM wp_comments')"
info "last comment: $(sql "SELECT CONCAT(comment_author, ' / ', LEFT(REPLACE(comment_content, CHAR(10), ' '), 40), ' / ', comment_date) FROM wp_comments ORDER BY comment_ID DESC LIMIT 1")"
info "last edited: $(sql "SELECT CONCAT(post_title, ' / ', post_modified) FROM wp_posts WHERE post_type IN ('page', 'post') AND post_status='publish' ORDER BY post_modified DESC LIMIT 1")"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
echo "By hand: comment as the second user and edit a page in the browser, sudo reboot and run this again, change WP_PORT in srcs/.env and make."
[ "$fail" = 0 ]
