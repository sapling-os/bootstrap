#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -e

R=/mnt/root/bootstrap
A=/mnt/esp/sources/archives
E=/mnt/esp/root/bin
S=/mnt/root
H=i386-unknown-linux-gnu
T=x86_64-sapling-linux-gnu
export PATH=$R/bin HOME=/root TMPDIR=$R/tmp LC_ALL=C
export CONFIG_SHELL=/bin/sh SHELL=/bin/sh _POSIX2_VERSION=199209
. /mnt/esp/stage1/lib.sh

# no g++ yet, configure still wants a c++ cpp
export CXXCPP="gcc -E -x c" ac_cv_prog_CXXCPP="gcc -E -x c"

LINUX=linux-4.19.325
GCC=gcc-4.7.4
GCCOPTS="--disable-bootstrap --disable-nls --disable-multilib --disable-libssp
 --disable-libgomp --disable-libmudflap --disable-libquadmath --disable-libitm
 --disable-lto --disable-plugin --disable-libada"

tool() { # pkg, ext, configure args
    begin $1; x=$2; shift 2
    unpack $pkg.$x
    cd $pkg
    case $pkg in findutils-*)
        # old gnulib, no idea what musl is
        edit 's/^ #error .*/  return __freadahead (fp);/;s/^#include "freadahead.h"/&\
#include <stdio_ext.h>/' gnulib/lib/freadahead.c
        edit 's/^ *#error .*/  if (0)/' gnulib/lib/fseeko.c ;;
    esac
    step "configure" env CC="gcc -static" CFLAGS="${CFLAGS--O2}" CXX=false \
        ./configure --prefix=$R --build=$H --host=$H --disable-nls "$@"
    step "make" make MAKEINFO=true
    install_tool make MAKEINFO=true DESTDIR=$R/stage-$pkg
    cd $R/src; rm -rf $pkg
}

# mv, other jobs may be running these
install_tool() {
    D=$R/stage-$pkg; rm -rf $D
    step "install" "$@" install
    mv -f $D$R/bin/* $R/bin/
    rm -rf $D$R/bin; cp -R $D$R/. $R/
    rm -rf $D
}

case $1 in
bzip2-1.0.8)
    begin $1; unpack $pkg.tar.gz; cd $pkg
    step "make" make CC="gcc -static" bzip2
    cp bzip2 $R/bin/bzip2.new; mv -f $R/bin/bzip2.new $R/bin/bzip2
    cd $R/src; rm -rf $pkg ;;
xz-5.2.5) tool $1 tar.gz --disable-shared --disable-threads ;;
# 1.12 breaks on names >100 chars, newer needs openat()
tar-1.15.1) export ac_cv_header_netdb_h=no; tool $1 tar.bz2 ;;
findutils-4.2.33) tool $1 tar.gz ;;
sed-4.2.2) tool $1 tar.bz2 ;;
# ELIDE_CODE = musl getopt
gawk-3.1.8) CFLAGS="-O2 -DELIDE_CODE"; tool $1 tar.bz2 ;;
m4-1.4.7) tool $1 tar.bz2 ;;
bison-2.3) tool $1 tar.bz2 ;;
flex-2.6.4) tool $1 tar.gz --disable-shared ;;
bc-1.06) tool $1 tar.gz ;;

linux-headers)
    begin $LINUX
    unpack $LINUX.tar.xz '--exclude=*/arch/[!xK]*/*' '--exclude=*/Documentation/*/*' \
        '--exclude=*/tools/testing/*' '--exclude=*/tools/perf/*' \
        '--exclude=*/drivers/gpu/drm/*/*.[ch]' '--exclude=*/sound/*.c' \
        '--exclude=*/drivers/media/*.[ch]' '--exclude=*/drivers/staging/*.[ch]'
    cd $LINUX
    step "install headers" make ARCH=x86_64 HOSTCC="gcc -static" \
        INSTALL_HDR_PATH=$S/usr headers_install ;;

binutils-source)
    begin binutils-2.30
    unpack $pkg.tar.xz '--exclude=*/testsuite/*/*' '--exclude=*/po/*.po' \
        '--exclude=*/po/*.gmo' ;;

cross-binutils)
    pkg=cross-binutils; log=$R/logs/$pkg.log; : >"$log"
    cd $R/src; rm -rf $pkg; mkdir $pkg; cd $pkg
    step "configure" env CC="gcc -static" CFLAGS=-O2 CXX=false \
        ../binutils-2.30/configure --build=$H --host=$H --target=$T --prefix=$R \
        --with-sysroot=$S --disable-nls --disable-shared --disable-werror \
        --disable-gdb --disable-plugins --disable-gold --disable-multilib
    step "make" make MAKEINFO=true
    step "install" make MAKEINFO=true install
    cd $R/src; rm -rf $pkg ;;

gcc-source)
    begin $GCC
    unpack $pkg.tar.bz2 '--exclude=*/testsuite/*/*' '--exclude=*/po/*.po' \
        '--exclude=*/po/*.gmo' '--exclude=*/libjava/*' '--exclude=*/libgo/*' \
        '--exclude=*/gcc/ada/*' '--exclude=*/gcc/go/*' '--exclude=*/gcc/java/*' \
        '--exclude=*/boehm-gc/*' '--exclude=*/libffi/*'
    for l in gmp-4.3.2.tar.bz2 mpfr-2.4.2.tar.bz2 mpc-0.8.1.tar.gz; do
        unpack $l
        n=${l%.tar.*}; mv $n $pkg/${n%-*}
    done ;;

# order: gcc, static libgcc, glibc, real libgcc, libstdc++
cross-gcc)
    pkg=cross-gcc; log=$R/logs/$pkg.log; : >"$log"
    cd $R/src; rm -rf $pkg; mkdir $pkg; cd $pkg
    # no glibc yet
    step "configure" env CC="gcc -static" CFLAGS=-O2 gcc_cv_libc_provides_ssp=yes \
        ../$GCC/configure --build=$H --host=$H --target=$T --prefix=$R \
        --with-sysroot=$S --enable-languages=c,c++ --enable-shared \
        --enable-threads=posix $GCCOPTS
    step "make compilers" make MAKEINFO=true all-gcc
    step "install compilers" make MAKEINFO=true install-gcc ;;

libgcc-first)
    pkg=cross-gcc; log=$R/logs/$pkg.log
    cd $R/src/$pkg
    # no libc headers, static only
    step "configure first libgcc" make MAKEINFO=true configure-target-libgcc
    ln -sf ../../../$GCC/libgcc/gthr-single.h $T/libgcc/gthr-default.h
    NOLIBC="enable_shared=no decimal_float=no INHIBIT_LIBC_CFLAGS=-Dinhibit_libc"
    step "make first libgcc" make -C $T/libgcc $NOLIBC all
    step "install first libgcc" make -C $T/libgcc $NOLIBC install
    # glibc wants libgcc_eh
    ln -sf libgcc.a $R/lib/gcc/$T/4.7.4/libgcc_eh.a ;;

glibc-2.17)
    begin $1
    unpack $pkg.tar.xz
    edit 's,/bin/pwd,pwd,g' $pkg/configure
    # binutils 2.30 chokes on versioned commons
    edit 's/^struct obstack \*_obstack_compat;/struct obstack *_obstack_compat = 0;/' \
        $pkg/malloc/obstack.c
    edit 's/^char \*\(loc[s12]\);/char *\1 = 0;/' $pkg/misc/regexp.c
    mkdir $pkg-build; cd $pkg-build
    # rpcgen builds against musl, which already has the bsd types
    step "configure" env libc_cv_ssp=no \
        BUILD_CC="gcc -static -D_GNU_SOURCE -D__u_char_defined -D__daddr_t_defined" \
        CC=$T-gcc AR=$T-ar RANLIB=$T-ranlib \
        libc_cv_forced_unwind=yes libc_cv_c_cleanup=yes \
        ../$pkg/configure --prefix=/usr --build=$H --host=$T \
        --with-headers=$S/usr/include --enable-kernel=2.6.32 --disable-profile \
        --disable-nscd --enable-obsolete-rpc
    step "make" make
    step "install" make install_root=$S install
    cd $R/src; rm -rf $pkg $pkg-build ;;

libgcc)
    pkg=cross-gcc; log=$R/logs/$pkg.log
    cd $R/src/$pkg
    # redo limits.h, glibc has one now
    rm -rf gcc/stmp-int-hdrs gcc/stmp-fixinc $T/libgcc
    rm -f $R/lib/gcc/$T/4.7.4/libgcc_eh.a
    step "make headers" make MAKEINFO=true all-gcc
    step "install headers" make MAKEINFO=true install-gcc
    step "make libgcc" make MAKEINFO=true all-target-libgcc
    step "install libgcc" make MAKEINFO=true install-target-libgcc ;;

libstdc++)
    pkg=cross-gcc; log=$R/logs/$pkg.log
    cd $R/src/$pkg
    # CXXFLAGS_FOR_TARGET is empty otherwise
    step "make libstdc++" make MAKEINFO=true CXXFLAGS_FOR_TARGET="-g -O2" \
        all-target-libstdc++-v3
    step "install libstdc++" make MAKEINFO=true install-target-libstdc++-v3
    cd $R/src; rm -rf $pkg ;;
*) echo "cross.sh: unknown target $1"; exit 1 ;;
esac
stamp $1
