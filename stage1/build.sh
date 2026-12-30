#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
R=/mnt/root/bootstrap
S=/mnt/root
export PATH=$R/bin HOME=/root TMPDIR=$R/tmp LC_ALL=C
export CONFIG_SHELL=/bin/sh SHELL=/bin/sh _POSIX2_VERSION=199209
. /mnt/esp/stage1/lib.sh
unset MAKEFLAGS
export PARALLEL=1

rm -rf $R/running; mkdir -p $R/running
# gcc uses lib/../lib64 so lib must exist
for d in bin sbin include lib lib64 libexec share share/man share/man/man1 \
    share/info share/doc share/locale; do mkdir -p $S/usr/$d $R/$d; done
mkdir -p $S/lib $S/lib64 $S/sbin $S/etc

status() {
    s=0
    while sleep 5 && kill -0 $$; do
        s=$((s + 5))
        now=$(cat $R/running/* | tr '\n' ',' | sed 's/,$//;s/,/, /g')
        printf '\r    %d:%02d  %-68.68s' $((s / 60)) $((s % 60)) "$now"
    done 2>/dev/null
}
say "Building the x86_64 toolchain, kernel and Stage 2 root with $jobs jobs"
status & ticker=$!
rc=0; make -j$jobs -f /mnt/esp/stage1/build.mk || rc=$?
{ kill $ticker; wait $ticker; } 2>/dev/null || :
printf '\r\033[K'
exit $rc
