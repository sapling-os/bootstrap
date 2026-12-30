#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
export PATH=/usr/bin:/bin:/sbin HOME=/root LC_ALL=C
L=/mnt/esp/state/stage2.log

say() {
    echo "$*"
    echo "$*" 2>/dev/null >/dev/ttyS0
    echo "$*" >>$L
}

fail() {
    say "STAGE2 FAILED: $*"
    echo "$*" >/mnt/esp/state/stage2.failed
    exit 1
}

if [ -e /mnt/esp/state/stage2.failed ]; then
    say "Stage 2 previously failed; remove state/stage2.failed on P1 to retry."
    exit 1
fi

if [ -e /mnt/esp/state/stage2.done ]; then
    case $(uname -r) in 7.*) . /mnt/esp/stage2/ready.sh; exit 0 ;; esac
    fail "the finished system started with Linux $(uname -r)"
fi

T=/work/check
rm -rf $T; mkdir -p $T && cd $T || fail "P3 workspace is not writable"

cat >t.cc <<'X'
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>
#include <pthread.h>
static void *f(void *p) { return p; }
int main() {
    std::vector<std::string> v;
    try { throw std::runtime_error("ok"); }
    catch (const std::exception &e) { v.push_back(e.what()); }
    pthread_t t; void *r = 0; int x;
    pthread_create(&t, 0, f, &x); pthread_join(t, &r);
    std::cout << v[0] << " " << (r == &x) << " " << sizeof(void *) << std::endl;
}
X
for o in "-O0" "-O2" "-O2 -static"; do
    g++ $o t.cc -o t -lpthread >t.log 2>&1 || fail "g++ $o: $(tail -n 5 t.log)"
    [ "$(./t)" = "ok 1 8" ] || fail "g++ $o built a bad program: $(./t 2>&1)"
done
# exit status after a pipe
r=$(echo | if false; then echo bad; else echo good; fi)
[ "$r" = good ] || fail "bash takes the wrong branch after a pipe"
ldd /usr/bin/xz >/dev/null 2>&1 || fail "ldd does not run"
[ "$(echo hit | gzip >z.gz; zgrep hit z.gz)" = hit ] || fail "zgrep is broken"
for p in make bash tar gzip xz bzip2 sed grep gawk find diff patch m4 sort ld; do
    $p --version >/dev/null 2>&1 </dev/null || fail "$p does not run"
done
cd /; rm -rf $T
say "STAGE2 SEED CHECKS PASSED: $(gcc --version | head -n 1), $(nproc) CPUs"

bash /mnt/esp/stage2/build.sh || fail "build.sh"
bash /mnt/esp/stage2/finish.sh || fail "finish.sh"
sync
umount /work; mount -o remount,ro /mnt/esp; mount -o remount,ro /
reboot -f
