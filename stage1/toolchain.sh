#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -e

R=/mnt/root/bootstrap
A=/mnt/esp/sources/archives
E=/mnt/esp/root/bin
T=i386-unknown-linux-musl
export PATH=$R/bin HOME=/root TMPDIR=$R/tmp LC_ALL=C
export CONFIG_SHELL=/bin/sh SHELL=/bin/sh _POSIX2_VERSION=199209
# tcc -ar can't append, so don't let libtool split ar calls
export lt_cv_sys_max_cmd_len=32768

. /mnt/esp/stage1/lib.sh

begin binutils-2.30
step "unpack" extract $E/unxz-i386 $A/$pkg.tar.xz \
    '--exclude=*/testsuite/*/*' '--exclude=*/po/*.po' '--exclude=*/po/*.gmo'
mkdir $pkg-build; cd $pkg-build
step "configure" env CC=tcc AR="tcc -ar" RANLIB=true CFLAGS= CXX=false \
    CXXCPP="tcc -E" ac_cv_prog_CXXCPP="tcc -E" \
    ../$pkg/configure --build=$T --host=$T --target=$T --prefix=$R \
    --disable-nls --disable-shared --disable-werror --disable-gdb \
    --disable-plugins --disable-gold --with-sysroot=/
step "make" env CXXCPP="tcc -E" ac_cv_prog_CXXCPP="tcc -E" make MAKEINFO=true
step "install" make MAKEINFO=true install
cd $R/src; rm -rf $pkg $pkg-build

cd $R/tmp
printf '.globl _start\n_start: movl $42,%%ebx\n movl $1,%%eax\n int $0x80\n' >t.s
as t.s -o t.o
ld t.o -o t
if ./t; then rc=0; else rc=$?; fi
[ $rc = 42 ] || { say "binutils check failed: exit $rc"; exit 1; }
rm -f t t.o t.s
say "binutils checks passed"

# newest gcc tcc can build
G=i386-unknown-linux-gnu
begin gcc-4.0.4
step "unpack" extract $E/unbz2-i386 $A/gcc-core-4.0.4.tar.bz2 \
    '--exclude=*/po/*.po' '--exclude=*/po/*.gmo'
cd $pkg
# tcc wants a size here
edit 's/ix86_attribute_table\[\]/ix86_attribute_table[10]/' gcc/config/i386/i386.c
# musl has no struct siginfo
edit 's/struct siginfo/siginfo_t/' gcc/config/i386/linux-unwind.h
edit 's/C_alloca/alloca/g' libiberty/alloca.c
edit 's/C_alloca/alloca/g' include/libiberty.h

GM="LIBGCC2_INCLUDES=-I$R/include NATIVE_SYSTEM_HEADER_DIR=$R/include STMP_FIXINC= MAKEINFO=true"
build_gcc404() { # pass, cc, cflags
    cd $R/src/gcc-4.0.4
    rm -rf build; mkdir build; cd build; ln -s . build-$G
    for d in libiberty libcpp gcc; do
        mkdir $d; cd $d
        step "pass $1: configure $d" env CC="$2" CFLAGS="$3 -DHAVE_ALLOCA_H" \
            /bin/sh ../../$d/configure --prefix=$R --build=$G --host=$G \
            --target=$G --disable-shared --disable-nls --disable-threads \
            --enable-languages=c --with-local-prefix=$R --program-transform-name=
        cd ..
    done
    mkdir -p gcc/include; cp ../gcc/gsyslimits.h gcc/include/syslimits.h
    for d in libiberty libcpp gcc; do step "pass $1: make $d" make -C $d $GM; done
    # normally fixincludes does this
    mkdir -p $R/lib/gcc/$G/4.0.4/install-tools/include $R/lib/gcc/$G/4.0.4/include
    step "pass $1: install" make -C gcc $GM install
    cp ../gcc/gsyslimits.h $R/lib/gcc/$G/4.0.4/include/syslimits.h
}

# 2 and 3 have to match
CC1=$R/libexec/gcc/$G/4.0.4/cc1
build_gcc404 1 tcc ""
# faster musl from here on
pkg=musl-1.1.24; log=$R/logs/$pkg.log
rebuild() { # goal, scratch dir
    make -f /mnt/esp/stage1/rebuild.mk R=$R O=$2 L=/mnt/esp/stage1 $1
}
step "rebuild with GCC" rebuild libc $R/tmp/libc1
cp $R/tmp/libc1/libc.a $R/lib/libc.a
pkg=gcc-4.0.4; log=$R/logs/$pkg.log
build_gcc404 2 "gcc -static" "-O2"
cp $CC1 $R/tmp/cc1.pass2
build_gcc404 3 "gcc -static" "-O2"
if cmp $CC1 $R/tmp/cc1.pass2; then
    say "gcc 4.0.4 passes 2 and 3 are identical"
else
    say "gcc 4.0.4 passes 2 and 3 differ"; exit 1
fi
rm -f $R/tmp/cc1.pass2
pkg=musl-1.1.24; log=$R/logs/$pkg.log
step "check the rebuilt musl" rebuild libc $R/tmp/libc3
if cmp $R/tmp/libc1/libc.a $R/tmp/libc3/libc.a; then
    say "musl built by passes 1 and 3 is identical"
else
    say "musl built by passes 1 and 3 differs"; exit 1
fi
rm -rf $R/tmp/libc1 $R/tmp/libc3
pkg=gcc-4.0.4
cd $R/src; rm -rf $pkg

cd $R/tmp
for o in -O0 -O2; do
    log=$R/logs/gcc-check.log
    gcc $o -static /mnt/esp/stage1/musl-test.c -o t >"$log" 2>&1 || {
        say "gcc 4.0.4 $o check failed: $(cat $log)"; exit 1; }
    [ "$(./t | tail -n 1)" = "musl smoke test passed" ] || {
        say "gcc 4.0.4 $o produced a bad program"; exit 1; }
done
rm -f t
say "$(gcc --version | sed 1q): checks passed"

# tcc-built ones are slow
pkg=tools; log=$R/logs/$pkg.log
say "Rebuilding the build tools with GCC"
step "make" rebuild tools $R/tmp/tools
[ "$($R/tmp/tools/bin/bash -c 'x=1; for i in 2 3; do x=$x$i; done; echo $x')" = 123 ] &&
    [ "$(printf 'a:\n\t@echo made' | $R/tmp/tools/bin/make -f -)" = made ] || {
    say "the rebuilt tools do not work"; exit 1; }
for f in $R/tmp/tools/bin/*; do mv -f $f $R/bin/; done
rm -rf $R/tmp/tools
