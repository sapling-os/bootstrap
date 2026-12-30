#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# mrustc -> rustc+cargo -> rustc+cargo again
set -eo pipefail
. /mnt/esp/stage2/lib.sh

V=1.90.0
M=$W/rust
X=x86_64-unknown-linux-gnu
export RUSTC_VERSION=$V MRUSTC_TARGET_VER=1.90 OUTDIR_SUF=-$V LLVM_TARGETS=X86

# mrustc eats up to 2GB per job, rustc ~1GB
each=2000000; [ $1 != rust ] || each=1000000
jobs=$(nproc)
mem=$(sed -n 's/^MemAvailable: *\([0-9]*\).*/\1/p' /proc/meminfo)
[ $jobs -le $((mem / each)) ] || jobs=$((mem / each))
[ $jobs -ge 1 ] || jobs=1
export PARLEVEL=$jobs

# mrustc forks when it's already huge
memory() {
    echo 1 >/proc/sys/vm/overcommit_memory
    [ -e /work/swap ] || { fallocate -l 16G /work/swap; chmod 600 /work/swap
        mkswap /work/swap; }
    grep '^/work/swap' /proc/swaps || swapon /work/swap
}

pkg=$1; log=$D/logs/$pkg.log; : >$log
case $1 in
rust-source)
    rm -rf $M; mkdir -p $M; cd $M
    step "unpack mrustc" tar xf $A/mrustc-0.12.0.tar.gz --strip-components=1
    # no prebuilt windows libs
    P=rustc-$V-src
    step "unpack rustc" tar xf $A/$P.tar.xz --exclude="$P/tests/*" \
        --exclude="$P/src/doc/*" --exclude="$P/src/gcc/*" \
        --exclude="$P/src/llvm-project/clang*" --exclude="$P/src/llvm-project/lld*" \
        --exclude="$P/src/llvm-project/compiler-rt" \
        --exclude="$P/src/llvm-project/llvm/test/*" \
        --exclude='*.lib' --exclude='*.a' --exclude='*.dll' --exclude='*.exe'
    step "patch" patch -p0 -d $P -i $M/$P.patch
    # major/minor are macros in glibc 2.17
    sed -i 's/^#pragma once/&\n#include <sys\/types.h>\n#undef major\n#undef minor/' \
        tools/minicargo/manifest.h
    # or make tries to download it
    touch $P.tar.gz; sleep 1; touch $P/extracted; sleep 1; touch $P/dl-version ;;
mrustc)
    cd $M
    step "make" make CXXFLAGS_EXTRA=-g0 all
    step "make minicargo" make -C tools/minicargo ;;
llvm)
    mkdir -p $M/rustc-$V-src/build; cd $M/rustc-$V-src/build
    step "configure" cmake -G "Unix Makefiles" -DCMAKE_BUILD_TYPE=Release \
        -DLLVM_TARGET_ARCH=x86_64 -DLLVM_DEFAULT_TARGET_TRIPLE=$X \
        -DLLVM_TARGETS_TO_BUILD=X86 -DLLVM_ENABLE_ASSERTIONS=OFF \
        -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_DOCS=OFF \
        -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_ZSTD=OFF \
        -DLLVM_ENABLE_TERMINFO=OFF -DLLVM_ENABLE_LIBEDIT=OFF -DLLVM_ENABLE_LIBXML2=OFF \
        -DLLVM_BUILD_TOOLS=OFF -DLLVM_BUILD_UTILS=OFF ../src/llvm-project/llvm
    step "make" make
    step "make llvm-config" make llvm-config ;;
rust-std)
    cd $M
    step "make" make -f minicargo.mk LIBS ;;
rustc-seed)
    cd $M
    step "add swap" memory
    step "make" make -f minicargo.mk output-$V/rustc
    check "rustc 1.90" ./output-$V/rustc --version ;;
cargo-seed)
    cd $M
    step "make" env LIBGIT2_SYS_USE_PKG_CONFIG=1 make -f minicargo.mk output-$V/cargo
    check "cargo 1.90" ./output-$V/cargo --version ;;
rust)
    cd $M/run_rustc; rm -rf output-$V
    # -j1, one crate is listed twice and races
    step "make first library" env MAKEFLAGS= make -j1 \
        output-$V/prefix-s/lib/rustlib/$X/lib/libstd.rlib
    step "make" make all
    O=$M/run_rustc/output-$V; R=/usr/lib/rust; L=$R/lib/rustlib/$X/lib
    rm -rf $R; mkdir -p $R/bin $L
    cp $O/prefix/bin/cargo $R/bin/
    cp $O/prefix/bin/rustc_binary $R/bin/rustc
    cp $O/prefix/lib/*.so $O/build-rustc/$X/release/deps/librustc_driver.so $R/lib/
    cp $O/build-std/$X/release/deps/*.{rlib,so} $L/
    strip -S $R/bin/* $R/lib/*.so
    ln -sf ../lib/rust/bin/{rustc,cargo} /usr/bin/
    check "rustc 1.90.0" rustc --version

    t=$W/rust-check; rm -rf $t; cp -r /mnt/esp/stage2/rust-check $t; cd $t
    step "check debug build" cargo build --offline
    check "42 true" target/debug/check
    step "check release build" cargo build --offline --release
    check "42 true" target/release/check
    cd $W; rm -rf $t ;;
graft)
    begin graft
    cp -r /mnt/esp/graft graft
    cd graft
    step "make" cargo build --release --offline --locked
    step "install" install -m 755 target/release/graft /usr/bin/graft
    cd $W; rm -rf graft
    check "graft " graft --version ;;
*) say "rust.sh: unknown part $1"; exit 1 ;;
esac
stamp $1
