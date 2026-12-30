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

X="--build=$H --host=$T --prefix=/usr --disable-nls"
cross() { # pkg, ext, configure args
    begin $1; x=$2; shift 2
    unpack $pkg.$x
    cd $pkg
    step "configure" env CC=$T-gcc CXX=$T-g++ CFLAGS=-O2 \
        CC_FOR_BUILD="gcc -static" ./configure $X --libdir=/usr/lib64 "$@"
    step "make" make MAKEINFO=true
    step "install" make MAKEINFO=true DESTDIR=$S install
    cd $R/src; rm -rf $pkg
}

case $1 in
kernel)
    LINUX=linux-4.19.325
    KM="ARCH=x86_64 CROSS_COMPILE=$T- CONFIG_SHELL=/bin/bash"
    # host tools want uapi headers, musl has none
    K=$R/kernel-headers
    mkdir -p $K
    for d in asm asm-generic linux; do ln -sfn $S/usr/include/$d $K/$d; done
    # gcc 4.0.4 has no __SIZEOF_*__
    kmake() { make $KM HOSTCC="gcc -static -idirafter $K -D__SIZEOF_LONG__=4" "$@"; }
    pkg=$LINUX; log=$R/logs/$pkg.log
    cd $R/src/$LINUX
    sed "s/@PARTUUID@/$(cat /mnt/esp/metadata/partuuid-p2)/" \
        /mnt/esp/stage2/kernel.fragment >$R/tmp/kernel.fragment
    step "configure" kmake KCONFIG_ALLCONFIG=$R/tmp/kernel.fragment allnoconfig
    # kconfig drops stuff with unmet deps and says nothing
    sed -n '/^CONFIG_.*=[^n]/p' $R/tmp/kernel.fragment | while read -r l; do
        grep -x -F -e "$l" .config >/dev/null || {
            say "kernel config lost: $l"; exit 1; }
    done || exit 1
    step "make" kmake KBUILD_BUILD_USER=sapling KBUILD_BUILD_HOST=stage1 bzImage
    mkdir -p $S/boot
    cp arch/x86/boot/bzImage $S/boot/vmlinuz-stage2
    cd $R/src; rm -rf $LINUX ;;

make-4.3) cross $1 tar.gz --without-guile ;;
# can't run these when cross compiling. get wexitstatus_offset wrong and
# $? after a pipe is garbage
bash-4.4.18)
    export bash_cv_wexitstatus_offset=8 bash_cv_job_control_missing=present \
        bash_cv_sys_named_pipes=present bash_cv_func_sigsetjmp=present \
        bash_cv_printf_a_format=yes bash_cv_ulimit_maxfds=yes \
        bash_cv_unusable_rtsigs=no bash_cv_func_strcoll_broken=no \
        bash_cv_getcwd_malloc=yes bash_cv_sys_siglist=yes \
        bash_cv_under_sys_siglist=yes bash_cv_wcwidth_broken=yes \
        ac_cv_func_chown_works=yes ac_cv_func_strcoll_works=yes \
        ac_cv_func_mmap_fixed_mapped=yes
    cross $1 tar.gz --without-bash-malloc ;;
coreutils-8.30) cross $1 tar.xz --enable-no-install-program=kill,uptime ;;
grep-3.4) cross $1 tar.xz --disable-perl-regexp ;;
gawk-4.2.1) cross $1 tar.xz --disable-extensions ;;
xz-5.2.5) cross $1 tar.gz --disable-static ;;
sed-4.8 | tar-1.32 | gzip-1.10 | diffutils-3.7 | findutils-4.7.0 | patch-2.7.6 | \
    m4-1.4.18) cross $1 tar.xz ;;
bzip2-1.0.8)
    begin $1
    unpack $pkg.tar.gz
    cd $pkg
    step "make" make CC=$T-gcc AR=$T-ar RANLIB=$T-ranlib libbz2.a bzip2 bzip2recover
    step "install" make CC=$T-gcc AR=$T-ar RANLIB=$T-ranlib PREFIX=$S/usr install
    cd $R/src; rm -rf $pkg ;;

binutils-2.30)
    pkg=native-binutils; log=$R/logs/$pkg.log; : >"$log"
    cd $R/src; rm -rf $pkg; mkdir $pkg; cd $pkg
    step "configure" env CC_FOR_BUILD="gcc -static" ../$1/configure $X --target=$T \
        --disable-werror --disable-gdb --disable-multilib --disable-gold
    step "make" make MAKEINFO=true
    step "install" make MAKEINFO=true DESTDIR=$S install
    cd $R/src; rm -rf $pkg $1 ;;

gcc-4.7.4)
    pkg=native-gcc; log=$R/logs/$pkg.log; : >"$log"
    cd $R/src; rm -rf $pkg; mkdir $pkg; cd $pkg
    step "configure" env CC_FOR_BUILD="gcc -static" CFLAGS=-O2 \
        ../$1/configure $X --target=$T --with-sysroot=/ --with-build-sysroot=$S \
        --enable-languages=c,c++ --enable-shared --enable-threads=posix \
        --disable-bootstrap --disable-multilib --disable-libssp --disable-libgomp \
        --disable-libmudflap --disable-libquadmath --disable-libitm --disable-lto \
        --disable-plugin --disable-libada
    step "make" make MAKEINFO=true all-gcc
    step "install" make MAKEINFO=true DESTDIR=$S install-gcc \
        install-libiberty
    cd $R/src; rm -rf $pkg ;;

# same libs the cross gcc uses, just moved
gcc-libraries)
    L=lib/gcc/$T/4.7.4
    cp $R/$L/*.[ao] $S/usr/$L/
    cp $R/$L/include/unwind.h $S/usr/$L/include/
    cp -d $R/$T/lib64/lib* $S/usr/lib64/
    mkdir -p $S/usr/include/c++ $S/usr/share/gcc-4.7.4
    cp -R $R/$T/include/c++/. $S/usr/include/c++/
    cp -R $R/share/gcc-4.7.4/. $S/usr/share/gcc-4.7.4/
    for f in $S/usr/lib64/lib*c++.la $S/usr/lib64/libstdc++.so.*.py; do
        sed "s,$R/$T/lib,/usr/lib,g;s,$R/,/usr/,g" $f >$R/tmp/$1
        cat $R/tmp/$1 >$f
        if grep $R $f >/dev/null; then say "$f still refers to Stage 1"; exit 1; fi
    done
    rm -f $R/tmp/$1; rm -rf $R/src/gcc-4.7.4 ;;

finish)
    pkg=finish
    ln -sf gcc $S/usr/bin/cc

    mkdir -p $S/bin $S/sbin $S/etc $S/root $S/tmp $S/var/tmp $S/proc $S/sys $S/dev \
        $S/run $S/mnt/esp $S/work
    chmod 1777 $S/tmp $S/var/tmp
    for p in bash sh; do ln -sf ../usr/bin/bash $S/bin/$p; done
    ln -sf ../usr/bin/pwd $S/bin/pwd
    echo 'root:x:0:0:root:/root:/bin/bash' >$S/etc/passwd
    echo 'root:x:0:' >$S/etc/group
    for f in lib64/ld-linux-x86-64.so.2 usr/bin/gcc usr/bin/g++ usr/bin/ld usr/bin/make \
        usr/bin/bash sbin/init boot/vmlinuz-stage2; do
        [ -f $S/$f ] || { say "Stage 2 root is missing $f"; exit 1; }
    done

    # some scripts have our build paths baked in
    find $S/usr/include -name '..install.cmd' -exec rm -f {} \;
    fixed=0
    for f in $S/usr/bin/* $S/usr/sbin/* $S/sbin/*; do
        [ -f $f ] && [ ! -h $f ] && [ "$(head -c 2 $f | tr -d '\0')" = "#!" ] || continue
        sed "s,$R/bin/,/usr/bin/,g" $f >$R/tmp/script
        cmp -s $R/tmp/script $f && continue
        cat $R/tmp/script >$f
        fixed=$((fixed + 1))
        if grep $R $f >/dev/null; then say "$f still refers to Stage 1"; exit 1; fi
    done
    rm -f $R/tmp/script
    say "Repointed $fixed installed scripts at the Stage 2 tools"
    say "Stage 2 seed root complete"

    # keep this last
    B=/mnt/esp/EFI/BOOT/BOOTX64.EFI
    sync
    cp $S/boot/vmlinuz-stage2 $B
    sync
    cmp $S/boot/vmlinuz-stage2 $B
    echo "stage1 complete" >/mnt/esp/state/stage1.done
    sync
    say "Stage 2 kernel installed; Stage 1 complete"
    exit 0 ;;
*) echo "seed.sh: unknown target $1"; exit 1 ;;
esac
stamp seed-$1
