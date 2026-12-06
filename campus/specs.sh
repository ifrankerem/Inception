#!/usr/bin/env bash
# Campus spec dump for Inception. Run once on the campus HOST, once inside the VM:
#   bash campus/specs.sh
# Writes campus/specs-<host|vm>-<hostname>-<date>.txt, then commits and pushes it.
cd "$(dirname "$0")" || exit 1

if systemd-detect-virt -q 2>/dev/null || grep -qi hypervisor /proc/cpuinfo 2>/dev/null; then kind=vm; else kind=host; fi
out="specs-$kind-$(hostname -s)-$(date +%F_%H%M).txt"

s() { echo; echo "=== $1"; shift; "$@" 2>&1; }
{
s date        date
s kind        echo "$kind"
s user        id
s os          sh -c 'cat /etc/os-release 2>/dev/null || sw_vers; uname -a'
s cpu         sh -c 'nproc 2>/dev/null || sysctl -n hw.ncpu; lscpu 2>/dev/null | grep -E "Model name|Virtualization|Hypervisor"'
s ram         sh -c 'free -h 2>/dev/null || sysctl -n hw.memsize'
s disk        sh -c 'df -h ~ /goinfre /sgoinfre 2>/dev/null; du -sh ~ 2>/dev/null'
s quota       sh -c 'quota -s 2>/dev/null || echo "no quota cmd"'
s sudo        sh -c 'sudo -n true 2>/dev/null && echo "sudo: YES" || echo "sudo: NO (cannot edit host /etc/hosts, cannot bind host port 443)"'
s virtualbox  sh -c 'VBoxManage --version; VBoxManage list vms; VBoxManage list systemproperties | grep -i "default machine folder"'
s other-hv    sh -c 'command -v qemu-system-x86_64 virt-manager vmware utm 2>/dev/null || echo none'
s docker      sh -c 'docker --version; docker compose version; docker-compose --version; systemctl is-enabled docker; id -nG | grep -qw docker && echo "in docker group" || echo "NOT in docker group"'
s tools       sh -c 'make --version | head -1; git --version; openssl version; command -v firefox chromium google-chrome'
s hosts       cat /etc/hosts
s listening   sh -c 'ss -tlnp 2>/dev/null || netstat -an | grep LISTEN'
s net-pull    sh -c 'timeout 60 docker pull -q debian:bookworm && echo "dockerhub pull OK" || echo "dockerhub pull FAILED (proxy? docker missing?)"'
s net-apt     sh -c 'timeout 10 curl -sI http://deb.debian.org | head -1 || echo "deb.debian.org unreachable"'
# mask user:pass@ so proxy credentials never reach git
s proxy       sh -c 'env | grep -i proxy | sed -E "s#//[^/@]*@#//***@#" || echo "no proxy env"'
} 2>&1 | tee "$out"

echo; echo "saved -> campus/$out"

# Campus machines often have no git identity; fall back to a neutral one.
id_opts=()
git config user.email >/dev/null || id_opts=(-c user.name=campus-specs -c user.email=campus-specs@localhost)

git add "$out" &&
git "${id_opts[@]}" commit -q -m "campus: add $kind specs from $(hostname -s)" &&
git "${id_opts[@]}" pull -q --rebase &&
git push -q && echo "pushed" ||
echo "push FAILED: copy campus/$out home by hand (ssh key? network?)"
