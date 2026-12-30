#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
hostname sapling
ip link set lo up
mkdir -p /work/graft/pkgs /work/graft/tmp
rm -rf /work/graft/tmp/*
mount --bind /work/graft/tmp /tmp && chmod 1777 /tmp
# write_usb --include-kernel-blobs puts these here
blobs=$(ls /mnt/esp/sources/kernel-blobs-*.tar.xz 2>/dev/null | tail -n 1)
if [ -n "$blobs" ] && [ ! -e /lib/firmware/.${blobs##*/} ]; then
    say "Installing network firmware from ${blobs##*/}"
    tar xf $blobs -C /lib/firmware --no-same-owner && sync &&
        : >/lib/firmware/.${blobs##*/} || say "The firmware did not install"
fi
load-drivers
if [ ! -e /mnt/esp/state/graft.ready ]; then
    bash /mnt/esp/stage2/smoke.sh >/var/lib/sapling/logs/ready.log 2>&1 ||
        fail "Graft does not work on Linux 7: $(tail -n 25 /var/lib/sapling/logs/ready.log)"
    echo "graft ready" >/mnt/esp/state/graft.ready; sync
fi
say "GRAFT READY: Linux $(uname -r), $(graft --version), $(gcc -dumpversion), $(rustc --version)"
cat <<'E'

  wifi-up                choose a Wi-Fi network, enter its password and connect
  net-up                 connect by cable, USB, or the saved Wi-Fi network
  graft avail            list the recipes in /var/cache/graft
  graft install NAME     build and install one
  sfdisk, mkfs.ext4, mkfs.vfat    prepare another disk
  poweroff, reboot

E
