#!/bin/sh
# Defense rehearsal, run on the HOST while the VM is up (SSH on port 2222):
# wipes Docker and the data in the VM, clones the repo on the host, copies it in,
# writes the secrets, runs make, then eval-check.sh, a reboot and a port change.
#   sh rehearse.sh                                  (GitHub, branch eval_ready)
#   sh rehearse.sh git@vogsphere...:...  ""         (vogsphere, default branch)
# Only the browser steps are by hand; the script waits for them.
# Overrides: PORT, VMUSER, DBPASS, ROOTPASS, ADMINPASS, USERPASS,
#            REBOOT (host command that reboots the VM; default: sudo reboot over ssh)
REPO=${1:-https://github.com/ifrankerem/Inception.git}
BRANCH=${2-eval_ready}
PORT=${PORT:-2222}
VMUSER=${VMUSER:-iarslan}
HERE=$(cd "$(dirname "$0")" && pwd)
VM="-p $PORT -o StrictHostKeyChecking=accept-new $VMUSER@localhost"
REBOOT=${REBOOT:-ssh -t $VM sudo reboot}

step() { printf '\n==== %s\n' "$1"; }
die() { echo "STOP: $1"; exit 1; }
check() { ssh $VM "sh -s evaltest" < "$HERE/eval-check.sh"; }
wait_ssh() {
	i=0
	until ssh -o ConnectTimeout=3 -o BatchMode=yes $VM true 2>/dev/null; do
		i=$((i + 1))
		[ $i -lt 60 ] || die "the VM does not answer on port $PORT"
		sleep 5
	done
}

step "SSH key (asks the VM password once, if the key is not there yet)"
ssh -o BatchMode=yes -o ConnectTimeout=5 $VM true 2>/dev/null || {
	[ -f "$HOME/.ssh/id_ed25519" ] || [ -f "$HOME/.ssh/id_rsa" ] || ssh-keygen -t ed25519 -N '' -f "$HOME/.ssh/id_ed25519"
	ssh-copy-id -p "$PORT" -o StrictHostKeyChecking=accept-new "$VMUSER@localhost" || die "ssh-copy-id failed"
}

step "Clone on the host: $REPO ${BRANCH:+(branch $BRANCH)}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
git clone -q ${BRANCH:+-b "$BRANCH"} "$REPO" "$TMP/evaltest" || die "git clone failed"
DATA=$(sed -n 's/^DATA_PATH=//p' "$TMP/evaltest/srcs/.env.example")
[ -n "$DATA" ] || die "no DATA_PATH in srcs/.env.example"

step "Wipe the VM: data in $DATA, then the evaluation sheet's cleanup command"
ssh $VM "[ ! -d '$DATA' ] || docker run --rm -v '$DATA':/data debian:bookworm find /data -mindepth 1 -delete; rm -rf ~/evaltest
	docker stop \$(docker ps -qa) >/dev/null 2>&1; docker rm \$(docker ps -qa) >/dev/null 2>&1
	docker rmi -f \$(docker images -qa) >/dev/null 2>&1; docker volume rm \$(docker volume ls -q) >/dev/null 2>&1
	docker network rm \$(docker network ls -q) >/dev/null 2>&1; docker ps -a; ls '$DATA' 2>&1 | head -n 3"

step "Copy into the VM and write the secrets"
tar -C "$TMP" -czf - evaltest | ssh $VM "tar -xzf -" || die "copy failed"
ssh $VM "cd evaltest && mkdir -p secrets && printf '%s' '${DBPASS:-dbpass}' > secrets/db_password.txt \
	&& printf '%s' '${ROOTPASS:-rootpass}' > secrets/db_root_password.txt \
	&& printf 'WP_ADMIN_PASSWORD=%s\nWP_USER_PASSWORD=%s\n' '${ADMINPASS:-adminpass}' '${USERPASS:-writerpass}' > secrets/credentials.txt"

step "make (builds every image from scratch, a few minutes)"
ssh $VM "cd evaltest && make" || die "make failed"

step "Checks"
check
fails=$?

step "In the VM's Firefox: https://$(sed -n 's/^DOMAIN_NAME=//p' "$TMP/evaltest/srcs/.env.example")"
echo "Write a comment as the second user and edit a page as the administrator."
printf 'Press Enter when done: '
read -r _
before=$(check | grep -E '^INFO  (comments|last)')
echo "$before"

step "Reboot the VM"
sh -c "$REBOOT"
sleep 15
wait_ssh
i=0
until [ "$(ssh $VM "docker ps -q | wc -l")" -ge 3 ] 2>/dev/null; do
	i=$((i + 1))
	[ $i -lt 40 ] || die "the containers did not come back after the reboot"
	sleep 3
done
check
fails=$((fails + $?))
after=$(check | grep -E '^INFO  (comments|last)')
if [ "$before" = "$after" ]; then
	echo "PASS  comments and the edited page survived the reboot"
else
	echo "FAIL  before and after the reboot differ:"
	printf '%s\n----\n%s\n' "$before" "$after"
	fails=$((fails + 1))
fi

step "Port change: WP_PORT=9001, make"
ssh $VM "cd evaltest && sed -i 's/^WP_PORT=.*/WP_PORT=9001/' srcs/.env && make >/dev/null 2>&1" || die "make with WP_PORT=9001 failed"
check
fails=$((fails + $?))
ssh $VM "docker exec wordpress grep -q '^listen = 9001' /etc/php/8.2/fpm/pool.d/www.conf" \
	&& echo "PASS  php-fpm listens on 9001" || { echo "FAIL  php-fpm does not listen on 9001"; fails=$((fails + 1)); }
ssh $VM "cd evaltest && sed -i 's/^WP_PORT=.*/WP_PORT=9000/' srcs/.env && make >/dev/null 2>&1" && echo "WP_PORT back to 9000"

step "Done: $fails failure(s)"
echo "The stack is still running in ~/evaltest in the VM. To remove it: ssh $VM, then cd evaltest && make fclean"
[ "$fails" = 0 ]
