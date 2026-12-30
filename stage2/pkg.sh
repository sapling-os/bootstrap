#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -eo pipefail
. /mnt/esp/stage2/lib.sh

O="--prefix=/usr --libdir=/usr/lib64 --sysconfdir=/etc --localstatedir=/var"
O="$O --disable-static --disable-nls"

unpack() {
    step "unpack" tar xf $A/$pkg.$1; cd $pkg
}
gnu() { # ext, configure args
    x=$1; shift
    unpack $x
    step "configure" ./configure $O CFLAGS=-O2 "$@"
    step "make" make MAKEINFO=true
    step "install" make MAKEINFO=true install
}

begin $1
case $1 in
zlib-*)
    unpack tar.gz
    step "configure" ./configure --prefix=/usr --libdir=/usr/lib64
    step "make" make
    step "install" make install ;;
perl-*)
    unpack tar.xz
    step "configure" sh Configure -des -Dprefix=/usr -Dvendorprefix=/usr \
        -Dlibpth="/usr/lib64 /lib64" -Dman1dir=none -Dman3dir=none \
        -Dcf_by=sapling -Dcf_email=root@localhost -Dperladmin=root@localhost
    step "make" make
    step "install" make install
    check ok perl -MPOSIX -MSocket -MDigest::SHA -e 'print "ok"' ;;
bison-*) gnu tar.xz ;;
bzip2-*)
    # python wants the .so
    unpack tar.gz
    step "make" make -f Makefile-libbz2_so
    step "install" cp -d libbz2.so.1.0 libbz2.so.1.0.8 /usr/lib64/
    ln -sf libbz2.so.1.0 /usr/lib64/libbz2.so ;;
flex-*) gnu tar.gz; ln -sf flex /usr/bin/lex ;;
bc-*)
    unpack tar.xz
    step "configure" env CC=gcc ./configure.sh --prefix=/usr --opt=2 \
        --disable-generated-tests --disable-man-pages --disable-nls
    step "make" make
    step "install" make install
    check 1267650600228229401496703205376 bash -c 'echo 2^100 | bc' ;;
pkgconf-*) gnu tar.xz; ln -sf pkgconf /usr/bin/pkg-config ;;
Python-*)
    unpack tar.xz
    step "configure" ./configure --prefix=/usr --without-ensurepip \
        --disable-test-modules
    step "make" make
    step "install" make install
    check ok python3 -c 'import bz2, ssl, zlib, lzma, json, subprocess; print("ok")' ;;
openssl-*)
    unpack tar.gz
    step "configure" ./Configure linux-x86_64 --prefix=/usr --libdir=lib64 \
        --openssldir=/etc/ssl shared no-tests no-docs
    step "make" make
    step "install" make install_sw install_ssldirs
    check "OpenSSL 3.5" openssl version ;;
elfutils-*)
    # kernel only needs libelf
    unpack tar.bz2
    step "configure" ./configure $O CFLAGS="-O2 -Wno-error" --disable-debuginfod \
        --disable-libdebuginfod --without-bzlib --without-lzma --without-zstd
    step "make" make -C lib
    step "make libelf" make -C libelf
    step "install" make -C libelf install
    install -m 644 config/libelf.pc /usr/lib64/pkgconfig/
    # glibc 2.17 elf.h is too old for linux 7
    install -m 644 libelf/elf.h /usr/include/elf.h ;;
libcap-*)
    unpack tar.xz
    step "make" make prefix=/usr lib=lib64 GOLANG=no PAM_CAP=no
    step "install" make prefix=/usr lib=lib64 GOLANG=no PAM_CAP=no \
        RAISE_SETFCAP=no install ;;
ninja-*)
    unpack tar.gz
    step "make" python3 configure.py --bootstrap
    step "install" install -m 755 ninja /usr/bin/ninja ;;
zstd-*)
    unpack tar.gz
    step "make" make -C lib libzstd
    step "make" make -C programs zstd
    step "install" make prefix=/usr libdir=/usr/lib64 install
    check ok bash -c 'echo ok | zstd | zstd -d' ;;
file-*) gnu tar.gz ;;
autoconf-* | automake-*) gnu tar.xz ;;
BLAKE3-*)
    unpack tar.gz
    step "make" gcc -O2 -Ic -o sum /mnt/esp/stage2/b3sum.c c/blake3.c \
        c/blake3_dispatch.c c/blake3_portable.c c/blake3_*_x86-64_unix.S
    step "install" install -m 755 sum /usr/bin/b3sum
    # empty input
    check af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262 \
        b3sum -- /dev/null ;;
kmod-*)
    unpack tar.xz
    step "configure" meson setup out --prefix=/usr --libdir=lib64 --sbindir=bin \
        --buildtype=release -Dmanpages=false -Dzstd=disabled -Dxz=disabled \
        -Dzlib=disabled -Dopenssl=disabled -Dbuild-tests=false \
        -Dbashcompletiondir=no -Dfishcompletiondir=no -Dzshcompletiondir=no
    step "make" ninja -C out
    step "install" ninja -C out install
    check "kmod version" modprobe --version ;;
libnl-*) gnu tar.gz --disable-cli ;;
iw-*)
    unpack tar.xz
    step "make" make
    step "install" make PREFIX=/usr SBINDIR=/usr/sbin install
    check "iw version" iw --version ;;
wpa_supplicant-*)
    unpack tar.gz; cd wpa_supplicant
    for o in DRIVER_NL80211 LIBNL32 CTRL_IFACE IPV6 SAE OWE SUITEB192 IEEE80211R \
        IEEE8021X_EAPOL EAP_MD5 EAP_MSCHAPV2 EAP_TLS EAP_PEAP EAP_TTLS EAP_GTC \
        EAP_PWD PKCS12 DEBUG_FILE IEEE80211AC IEEE80211AX AP; do
        echo "CONFIG_$o=y"; done >.config
    printf 'CONFIG_BACKEND=file\nCONFIG_TLS=openssl\n' >>.config
    step "make" make LIBDIR=/usr/lib64 BINDIR=/usr/sbin
    step "install" install -m 755 wpa_supplicant wpa_cli wpa_passphrase /usr/sbin/
    check "wpa_supplicant v2" wpa_supplicant -v ;;
wireless-regdb-*)
    unpack tar.xz
    # must match exactly or the signature is no good
    step "make" python3 db2fw.py rebuilt.db db.txt
    step "compare" cmp rebuilt.db regulatory.db
    mkdir -p /lib/firmware
    step "install" install -m 644 rebuilt.db /lib/firmware/regulatory.db
    install -m 644 regulatory.db.p7s /lib/firmware/ ;;
meson-*)
    unpack tar.gz
    rm -rf /usr/lib/meson; mkdir -p /usr/lib/meson
    step "install" cp -r mesonbuild meson.py /usr/lib/meson/
    ln -sf ../lib/meson/meson.py /usr/bin/meson
    check 1.12.0 meson --version ;;
cmake-*)
    unpack tar.gz
    step "configure" ./bootstrap --prefix=/usr --parallel=$(nproc) -- \
        -DCMAKE_USE_OPENSSL=OFF -DBUILD_CursesDialog=OFF -DBUILD_TESTING=OFF
    step "make" make
    step "install" make install ;;
texinfo-*) gnu tar.xz ;;
util-linux-*)
    gnu tar.xz --without-python --without-ncurses --without-ncursesw \
        --without-tinfo --without-readline --without-systemd --without-udev \
        --disable-liblastlog2 --disable-lsfd --disable-login --disable-su --disable-runuser \
        --disable-nologin --disable-chfn-chsh --disable-setpriv --disable-pylibmount \
        --disable-makeinstall-chown --disable-makeinstall-setuid \
        --disable-bash-completion --disable-asciidoc --bindir=/usr/bin \
        --sbindir=/usr/sbin
    check sfdisk sfdisk --version ;;
e2fsprogs-*)
    gnu tar.gz --sbindir=/usr/sbin --enable-elf-shlibs --disable-libblkid \
        --disable-libuuid --disable-uuidd --disable-fsck --with-udev-rules-dir=no \
        --with-systemd-unit-dir=no --with-crond-dir=no
    truncate -s 16M t.img
    check "" mke2fs -q -t ext4 -F t.img
    check "" e2fsck -fn t.img ;;
bubblewrap-*)
    unpack tar.xz
    step "configure" meson setup out --prefix=/usr --buildtype=release \
        -Dman=disabled -Dselinux=disabled -Dtests=false -Dbash_completion=disabled \
        -Dzsh_completion=disabled
    step "make" ninja -C out
    step "install" ninja -C out install
    check ok bwrap --unshare-user --uid 0 --unshare-pid --unshare-net \
        --ro-bind / / --proc /proc --dev /dev --tmpfs /tmp /bin/sh -c 'echo ok' ;;
cacert)
    mkdir -p /etc/ssl/certs
    step "install" install -m 644 $A/cacert-2026-12-03.pem \
        /etc/ssl/certs/ca-certificates.crt
    ln -sf certs/ca-certificates.crt /etc/ssl/cert.pem ;;
curl-*)
    gnu tar.xz --with-openssl --with-zlib --without-libpsl --without-brotli \
        --without-zstd --without-nghttp2 --without-libidn2 --disable-ldap \
        --disable-manual --with-ca-bundle=/etc/ssl/certs/ca-certificates.crt
    check https curl --version ;;
git-*)
    unpack tar.xz
    G="prefix=/usr NO_TCLTK=1 NO_GETTEXT=1 NO_EXPAT=1 NO_PYTHON=1 NO_RUST=1"
    G="$G CSPRNG_METHOD=urandom INSTALL_SYMLINKS=1 NO_INSTALL_HARDLINKS=1 CURL_CONFIG=curl-config"
    step "make" make $G all
    step "install" make $G install
    check https ls /usr/libexec/git-core ;;
busybox-*)
    # only fills gaps
    unpack tar.bz2
    step "configure" make defconfig
    for o in TC USE_BB_CRYPT_YES; do sed -i "s/^CONFIG_$o=y/# CONFIG_$o is not set/" .config; done
    step "make" make
    install -m 755 busybox /usr/bin/busybox
    for p in ip ifconfig route udhcpc ping ping6 nslookup netstat wget nc arping \
        ps top free pgrep pkill killall \
        pidof kill uptime vi less clear reset hostname which unzip cpio time watch \
        poweroff reboot halt fuser lspci lsusb loadkmap setfont stty chvt xxd; do
        [ -e /usr/bin/$p ] || [ -e /usr/sbin/$p ] || ln -s busybox /usr/bin/$p
    done
    check BusyBox busybox ;;
dosfstools-*)
    gnu tar.gz --sbindir=/usr/sbin --enable-compat-symlinks
    truncate -s 64M t.img
    check "" mkfs.vfat -F 32 t.img ;;
libgpg-error-* | libgcrypt-* | libassuan-* | libksba-* | npth-*)
    gnu tar.bz2 ;;
gnupg-*)
    gnu tar.bz2 --disable-dirmngr --disable-scdaemon --disable-doc --disable-gpgsm \
        --disable-ldap --disable-sqlite --disable-ntbtls --disable-gnutls
    check "gpg (GnuPG) 2.5" gpg --version ;;
linux-*)
    unpack tar.xz
    sed "s/@PARTUUID@/$(cat /mnt/esp/metadata/partuuid-p2)/" \
        /mnt/esp/stage2/linux7.fragment >linux7.fragment
    step "configure" make KCONFIG_ALLCONFIG=linux7.fragment allnoconfig
    # same kconfig check as stage1
    lost=$(sed -n '/^CONFIG_.*=[^n]/p' linux7.fragment | grep -vxFf .config) &&
        { say "kernel config lost: $lost"; exit 1; }
    step "make" make KBUILD_BUILD_USER=sapling KBUILD_BUILD_HOST=stage2 bzImage modules
    step "install" install -m 644 arch/x86/boot/bzImage /boot/vmlinuz-linux7
    step "install modules" make INSTALL_MOD_STRIP=1 modules_install ;;
*) say "pkg.sh: unknown package $1"; exit 1 ;;
esac
cd $W; rm -rf $1
stamp $1
