#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -e

R=/mnt/root/bootstrap
A=/mnt/esp/sources/archives
E=/mnt/esp/root/bin
export PATH=$R/bin
# for head -1, tail +2, sort +1
export _POSIX2_VERSION=199209
export HOME=/root TMPDIR=$R/tmp LC_ALL=C
export CC=tcc CFLAGS= CONFIG_SHELL=/bin/sh SHELL=/bin/sh

mkdir -p $R/tmp $R/logs /tmp
[ -c /dev/null ] || mknod /dev/null c 1 3
[ -c /dev/zero ] || mknod /dev/zero c 1 5
[ -c /dev/tty ] || mknod /dev/tty c 5 0
chmod 666 /dev/null /dev/zero /dev/tty 2>/dev/null || :

say() {
    echo "$*"
    echo "[$(date +%H:%M:%S)] $*" >>/mnt/esp/state/stage1.log
}

fail() {
    say "userland: $1 failed; last log lines:"
    say "$(tail -n 25 "$log")"
    exit 1
}

unpack() {
    cd $R/src
    rm -rf "$1"
    if [ -x $R/bin/tar ] && [ -x $R/bin/gzip ]; then
        gzip -dc "$A/$1.tar.gz" | tar xf -
    else
        $E/ungz-i386 --file "$A/$1.tar.gz" --output "$R/src/$1.tar"
        $E/untar-i386 --file "$R/src/$1.tar"
        rm -f "$R/src/$1.tar"
        # untar-i386 ignores modes
        chmod -R u+rwx "$1"
    fi >"$log" 2>&1 || fail "unpacking $1"
    cd "$1"
}

build() {
    pkg=$1; shift
    log=$R/logs/$pkg.log
    say "Building $pkg"
    unpack "$pkg"
    /bin/sh ./configure --prefix=$R --disable-nls "$@" i386-pc-linux-gnu \
        >"$log" 2>&1 </dev/null || fail "$pkg configure"
    make CC=tcc AR="tcc -ar" RANLIB=true >>"$log" 2>&1 </dev/null ||
        fail "$pkg make"
    make CC=tcc AR="tcc -ar" RANLIB=true install >>"$log" 2>&1 </dev/null ||
        fail "$pkg install"
}

build gzip-1.2.4
# no rexec() in musl
export ac_cv_header_netdb_h=no
build tar-1.12
unset ac_cv_header_netdb_h
build patch-2.5.9
build diffutils-2.7
build gawk-3.0.4

# tee() clashes with musl fcntl.h
log=$R/logs/tee.log
say "Building tee"
cd $R/src/coreutils-5.0
sed 's/^tee (/tee_files (/;s/ tee (/ tee_files (/' src/tee.c >src/tee-musl.c
tcc -DHAVE_CONFIG_H '-DLOCALEDIR="/nonexistent"' -I. -Ilib -Isrc \
    -o $R/bin/tee src/tee-musl.c $R/build/coreutils/libfetish.a \
    >"$log" 2>&1 || fail tee

cd $R/tmp
rm -rf check; mkdir check; cd check
printf 'one\ntwo\nthree\n' >a
sed 's/two/2/' a >b
diff -u a b >p || [ $? = 1 ]
cp a c
patch c p >/dev/null
cmp b c
mkdir d; cp a b d
tar cf - d | gzip -9 >d.tar.gz
rm -rf d; gzip -dc d.tar.gz | tar xf -
cmp a d/a
[ "$(awk '{ n += length($0) } END { print n }' a | tee t)" = 11 ]
[ "$(cat t)" = 11 ]
[ "$(sort a | tr '\n' ' ')" = "one three two " ]
[ "$(grep -c '^t' a)" = 2 ]
cd ..; rm -rf check
say "i386 userland checks passed"
