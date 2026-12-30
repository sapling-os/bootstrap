# SPDX-License-Identifier: GPL-3.0-or-later
A=/mnt/esp/sources/archives
W=/work/build
D=/var/lib/sapling
T=x86_64-sapling-linux-gnu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME=/root LC_ALL=C
export PKG_CONFIG_PATH=/usr/lib64/pkgconfig:/usr/share/pkgconfig
export TAR_OPTIONS=--no-same-owner
mkdir -p $W $D/stamps $D/logs $D/running

say() {
    echo "$*"
    echo "$*" 2>/dev/null >/dev/ttyS0 || :
    echo "[$(date +%H:%M:%S)] $*" >>/mnt/esp/state/stage2.log
}

begin() {
    pkg=$1; log=$D/logs/$pkg.log; : >$log
    cd $W; rm -rf $pkg $pkg-build
}

step() { # msg, cmd...
    say "$pkg: $1"; echo "$pkg $1" >$D/running/$pkg; shift
    rc=0; "$@" >>$log 2>&1 </dev/null || rc=$?
    rm -f $D/running/$pkg
    [ $rc = 0 ] || {
        say "$pkg failed: $*"; say "$(tail -n 25 $log)"; exit 1; }
}

check() { # expected, cmd...
    want=$1; shift
    got=$("$@" 2>&1 </dev/null) || { say "$pkg check failed: $*: $got"; exit 1; }
    case $got in *"$want"*) ;; *) say "$pkg check: $*: $got"; exit 1 ;; esac
}

built() { [ -f $D/stamps/$1 ]; }
stamp() { sync; : >$D/stamps/$1; sync; }
