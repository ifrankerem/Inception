#!/bin/sh
# Create the Debian 13 VM and install it with no questions, then run vm-setup.sh
# inside it. Needs only VirtualBox and curl on the host, no sudo.
#   sh make-vm.sh                  (campus: VM goes to /goinfre/$USER)
#   BASE=~/vms sh make-vm.sh       (anywhere else)
# Overrides: VM, LOGIN, MEM (MB), CPUS, DISK (MB)
set -eu

VM=${VM:-inception}
LOGIN=${LOGIN:-iarslan}
MEM=${MEM:-4096}
CPUS=${CPUS:-2}
DISK=${DISK:-20480}
REPO=https://github.com/ifrankerem/Inception.git
# shortcut: "current" points to Debian 14 once it ships; then use cdimage/archive/13.x.y/
MIRROR=https://cdimage.debian.org/debian-cd/current/amd64/iso-cd
if [ -d /goinfre ]; then BASE=${BASE:-/goinfre/$USER}; else BASE=${BASE:-$HOME/VirtualBox VMs}; fi

VBoxManage showvminfo "$VM" >/dev/null 2>&1 && {
	echo "VM '$VM' already exists. To start over: VBoxManage unregistervm $VM --delete"
	exit 1
}
mkdir -p "$BASE"
chmod 700 "$BASE"   # VirtualBox keeps the generated preseed (with the password) here
cd "$BASE"

# Debian netinst ISO, checked against Debian's SHA256SUMS; kept for the next run
curl -fsSL -o SHA256SUMS "$MIRROR/SHA256SUMS"
ISO=$(grep -o 'debian-[0-9.]*-amd64-netinst\.iso' SHA256SUMS | head -n 1)
[ -f "$ISO" ] || curl -fL -o "$ISO" "$MIRROR/$ISO"
grep " $ISO\$" SHA256SUMS | sha256sum -c -

# The installed VirtualBox's own Debian template plus our choices (later lines win)
# Keyboard stays us: VirtualBox passes it as a boot parameter, which wins over the preseed
# Its folder depends on how VirtualBox was installed; TEMPLATE=/path/debian_preseed.cfg overrides
TEMPLATE=${TEMPLATE:-$(find /usr /opt -path '*/UnattendedTemplates/debian_preseed.cfg' 2>/dev/null | head -n 1)}
[ -f "$TEMPLATE" ] || {
	echo "VirtualBox debian_preseed.cfg not found. Look for it with:"
	echo "  find / -name debian_preseed.cfg 2>/dev/null"
	echo "then run: TEMPLATE=/that/path sh make-vm.sh"
	exit 1
}
{
	cat "$TEMPLATE"
	echo
	echo "d-i base-installer/kernel/override-image string linux-image-amd64"
	echo "tasksel tasksel/first multiselect standard, xfce-desktop, ssh-server"
} > preseed.cfg

PASSFILE=$(mktemp "$BASE/.pass.XXXXXX")
trap 'stty echo 2>/dev/null; rm -f "$PASSFILE"' EXIT
trap 'exit 1' INT TERM
stty -echo
printf 'Password for %s (sudo user): ' "$LOGIN"; read -r PASS; echo
printf 'Again: '; read -r PASS2; echo
stty echo
[ -n "$PASS" ] && [ "$PASS" = "$PASS2" ] || { echo "passwords empty or different"; exit 1; }
printf '%s' "$PASS" > "$PASSFILE"

VBoxManage createvm --name "$VM" --ostype Debian_64 --basefolder "$BASE" --register
# USB tablet: the pointer moves in and out of the VM window without being captured
# Host port 2222 reaches the VM's SSH, to copy the repo in: scp -P 2222 -r repo $LOGIN@localhost:~/
VBoxManage modifyvm "$VM" --memory "$MEM" --cpus "$CPUS" --nic1 nat --usbohci on --mouse usbtablet --natpf1 "ssh,tcp,127.0.0.1,2222,,22"
VBoxManage createmedium disk --filename "$BASE/$VM/$VM.vdi" --size "$DISK"
VBoxManage storagectl "$VM" --name SATA --add sata --controller IntelAhci
VBoxManage storageattach "$VM" --storagectl SATA --port 0 --device 0 --type hdd --medium "$BASE/$VM/$VM.vdi"
VBoxManage storagectl "$VM" --name IDE --add ide

# The post-install command runs in the installer, outside the new system: chroot into it.
VBoxManage unattended install "$VM" \
	--iso="$BASE/$ISO" \
	--user="$LOGIN" --full-user-name="$LOGIN" --password-file="$PASSFILE" \
	--time-zone=Europe/Istanbul --country=TR \
	--script-template="$BASE/preseed.cfg" \
	--post-install-command="chroot /target sh -c 'apt-get install -y git && su - $LOGIN -c \"git clone $REPO\" && sh /home/$LOGIN/Inception/campus/vm-setup.sh'" \
	--start-vm=gui

echo "Installing in the VM window (about 15-30 min). It reboots to a login screen when done."
echo "Log inside the VM: /var/log/vboxpostinstall.log"
echo "Then from a host terminal: scp -P 2222 -r repo $LOGIN@localhost:~/"
