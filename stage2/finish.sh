#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -eo pipefail
. /mnt/esp/stage2/lib.sh
say "Configuring the Graft environment"

echo sapling >/etc/hostname
printf '127.0.0.1 localhost sapling\n::1 localhost sapling\n' >/etc/hosts
printf 'passwd: files\ngroup: files\nshadow: files\nhosts: files dns\n' >/etc/nsswitch.conf
printf '/bin/sh\n/bin/bash\n' >/etc/shells
grep '^nobody:' /etc/passwd >/dev/null || {
    echo 'nobody:x:65534:65534:nobody:/nonexistent:/bin/false' >>/etc/passwd
    echo 'nogroup:x:65534:' >>/etc/group; }
cat >/etc/os-release <<'E'
NAME="Sapling"
ID=sapling
PRETTY_NAME="Sapling bootstrap (Linux 7, Graft)"
E
cat >/root/.bashrc <<'E'
export LC_ALL=C EDITOR=vi PAGER=less
PS1='[sapling \w]# '
alias ls='ls --color=auto' ll='ls -l'
eval "$(graft --completions bash)"
E
ln -sf busybox /usr/bin/pager

# recipes look in /host
ln -sfn usr /host

mkdir -p /var/cache/graft/db
cp /mnt/esp/recipes/*.graft /var/cache/graft/
cat >/etc/graft.toml <<'E'
[paths]
root = "/"
graft_directory = "/var/cache/graft/"
db_directory = "/var/cache/graft/db/"
pkg_cache_directory = "/work/graft/pkgs/"
E

mkdir -p /usr/share/udhcpc
install -m 755 /mnt/esp/stage2/net/udhcpc.script /usr/share/udhcpc/default.script
install -m 755 /mnt/esp/stage2/net/{load-drivers,net-up,wifi-up} /usr/sbin/

mkdir -p /work/graft/pkgs /work/graft/tmp
bash /mnt/esp/stage2/smoke.sh >>$D/logs/smoke.log 2>&1 || {
    say "Graft smoke test failed: $(tail -n 25 $D/logs/smoke.log)"; exit 1; }
say "Graft builds, installs and removes a package"

# add a journal
root=/dev/$(sed -n 's/^DEVNAME=//p' /sys/dev/block/$(mountpoint -d /)/uevent)
dumpe2fs -h $root 2>/dev/null | grep has_journal >/dev/null ||
    tune2fs -j $root >>$D/logs/smoke.log 2>&1
swapoff -a; rm -rf /work/swap $W $D/running /boot/vmlinuz-stage2

# keep this last
B=/mnt/esp/EFI/BOOT/BOOTX64.EFI
sync
cp /boot/vmlinuz-linux7 $B; sync
cmp /boot/vmlinuz-linux7 $B
echo "stage2 complete" >/mnt/esp/state/stage2.done; sync
say "STAGE2 BUILDS COMPLETE: restarting into Linux 7"
