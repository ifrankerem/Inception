#!/bin/sh
# One-time setup inside the Debian 13 VM (home and campus must match).
# Run as root after a fresh install:  su -  then  sh vm-setup.sh
# Steps follow https://docs.docker.com/engine/install/debian/
set -eu

LOGIN=iarslan

[ "$(id -u)" -eq 0 ] || { echo "run as root (su -)"; exit 1; }
id "$LOGIN" >/dev/null || { echo "user $LOGIN missing: create it in the installer"; exit 1; }

# The installer leaves the install ISO as an apt source; apt-get update fails on it
[ ! -f /etc/apt/sources.list ] || sed -i 's/^deb cdrom:/# deb cdrom:/' /etc/apt/sources.list

apt-get update
apt-get install -y ca-certificates curl sudo git make

# Docker's official apt repository
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
cat > /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: $(. /etc/os-release && echo "$VERSION_CODENAME")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

usermod -aG docker,sudo "$LOGIN"

grep -q "$LOGIN.42.fr" /etc/hosts || echo "127.0.0.1 $LOGIN.42.fr" >> /etc/hosts

install -d -o "$LOGIN" -g "$LOGIN" "/home/$LOGIN/data" "/home/$LOGIN/data/mariadb" "/home/$LOGIN/data/wordpress"

docker --version
docker compose version
echo "done: log out and back in as $LOGIN so the docker group applies"
