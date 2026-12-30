#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -eo pipefail
. /mnt/esp/stage2/lib.sh

begin gcc-10.4.0; rm -rf check
step "unpack" tar xf $A/$pkg.tar.xz --exclude='*/testsuite/*/*'
for a in gmp-6.1.0.tar.bz2 mpfr-3.1.6.tar.bz2 mpc-1.0.3.tar.gz; do
    n=${a%.tar.*}
    step "unpack $n" tar xf $A/$a -C $pkg
    mv $pkg/$n $pkg/${n%-*}
done
mkdir $pkg-build; cd $pkg-build
# -g fills up P3
step "configure" ../$pkg/configure --prefix=/usr --build=$T \
    --enable-languages=c,c++ --enable-threads=posix --disable-multilib \
    --disable-nls --disable-libsanitizer --disable-bootstrap \
    CFLAGS=-O2 CXXFLAGS=-O2 CFLAGS_FOR_TARGET=-O2 CXXFLAGS_FOR_TARGET=-O2
step "make" make MAKEINFO=true

# try it before clobbering the good one
step "staged install" make MAKEINFO=true DESTDIR=$W/check install
cat >$W/t.cc <<'X'
#include <iostream>
#include <map>
#include <optional>
#include <stdexcept>
#include <string>
#include <thread>
int main() {
std::map<std::string, int> m{{"a", 1}, {"b", 2}};
std::optional<int> r;
int sum = 0;
for (auto &[k, v] : m) sum += v;
std::thread t([&] {
    try { throw std::runtime_error("x"); }
    catch (const std::exception &) { r = sum; }
});
t.join();
std::cout << __GNUC__ << " " << r.value() << std::endl;
}
X
for o in "-O0" "-O2" "-O2 -static-libstdc++"; do
    step "check $o" $W/check/usr/bin/g++ -std=c++17 $o $W/t.cc -o $W/t -pthread
    r=$(LD_LIBRARY_PATH=$W/check/usr/lib64 $W/t 2>&1) || :
    [ "$r" = "10 3" ] || { say "$pkg $o built a bad program: $r"; exit 1; }
done
step "install" make MAKEINFO=true install
rm -rf /usr/lib/gcc/$T/4.7.4 /usr/libexec/gcc/$T/4.7.4
[ "$(g++ -std=c++17 $W/t.cc -o $W/t -pthread && $W/t)" = "10 3" ] || {
    say "installed $pkg does not work"; exit 1; }
cd /; rm -rf $W/$pkg $W/$pkg-build $W/check $W/t $W/t.cc
stamp $pkg
say "$(gcc --version | head -n 1) installed"
