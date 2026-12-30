#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
. /mnt/esp/stage2/lib.sh
rm -f $D/running/*
jobs=$(nproc)

status() {
    s=0
    while sleep 5 && kill -0 $$; do
        s=$((s + 5))
        now=$(cat $D/running/* | tr '\n' ',' | sed 's/,$//;s/,/, /g')
        printf '\r    %d:%02d  %-68.68s' $((s / 60)) $((s % 60)) "$now"
    done 2>/dev/null
}
status & ticker=$!
rc=0; make -j$jobs -f /mnt/esp/stage2/build.mk "$@" || rc=$?
{ kill $ticker; wait $ticker; } 2>/dev/null || :
printf '\r\033[K'
exit $rc
