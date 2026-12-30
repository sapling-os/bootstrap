#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# unpack + patch the trees for P1, starts over if any input changed
set -Eeuo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

linux="$(local_project linux-2.4-uefi "${LINUX_SRC:-}")"
stamp="$(
	{
		awk -F'\t' '!/^#/ && $6 != "" && $6 != "-"' "$MANIFEST"
		find patches host/prepare_sources.sh stage1/make-config.h ${linux:+"$linux"} \
			-name .git -prune -o -type f -print0 |
			LC_ALL=C sort -z | xargs -0 sha256sum
	} | sha256sum
)"
if [[ -f "$SRC/.stamp" && "$(<"$SRC/.stamp")" == "$stamp" ]]; then
	exit 0
fi

rm -rf "$SRC"
mkdir -p "$SRC"
while IFS=$'\t' read -r name _ _ sha256 archive dest strip; do
	[[ -n "$name" && "$name" != \#* && "$dest" != - && "$sha256" != unpinned ]] || continue
	echo "Extracting $name..." >&2
	mkdir -p "$SRC/$dest"
	tar xf "$CACHE/$archive" -C "$SRC/$dest" --strip-components="$strip"
done <"$MANIFEST"

LINUX="$(cd "${linux:-$SRC/linux-2.4-uefi}" && pwd)"
P="$PWD/patches"
STAGE1="$PWD/stage1"
cd "$SRC"

apply() {
	local tree="$1" p
	shift
	for p in "$@"; do
		patch -s -d "$tree" -p1 <"$p"
	done
}

apply stage0-uefi "$P"/{posix-runner,stage0-uefi-bootstrap,stage0-uefi-memory}.diff \
	"$P"/stage0-uefi-quiet{,-kaem,-hex2}.diff
apply tinycc "$P/tinycc.diff"
apply pnut "$P"/pnut-{libc-alloc,no-short-circuit,float-libc}.diff
apply make-3.82 "$P/make-3.82.diff"
cp "$STAGE1/make-config.h" make-3.82/config.h

"$LINUX/prepare" linux-2.4.26

apply musl-1.1.24 "$P"/musl-1.1.24/{va_list,avoid_set_thread_area,avoid_sys_clone}.patch \
	"$P"/musl-1.1.24/{madvise_preserve_errno,fenv,sigsetjmp,utime_fallback}.patch
cd musl-1.1.24
rm -rf src/complex
mkdir -p obj/include/bits obj/src/internal stage1-include
sed -f tools/mkalltypes.sed arch/i386/bits/alltypes.h.in include/alltypes.h.in \
	>obj/include/bits/alltypes.h
{
	cat arch/i386/bits/syscall.h.in
	sed -n 's/__NR_/SYS_/p' arch/i386/bits/syscall.h.in
} >obj/include/bits/syscall.h
echo '#define VERSION "1.1.24"' >obj/src/internal/version.h
cp -r include/. arch/generic/bits arch/i386/bits obj/include/bits stage1-include/
find stage1-include -name '*.in' -delete
(cd stage1-include && find * -name '*.h') | LC_ALL=C sort >stage1-headers.list
# i386/ files win over generic ones
ls src/*/i386/*.[csS] src/*/*.c |
	awk '{ k = $0; a = sub("/i386/", "/", k); sub(/\.[csS]$/, "", k) }
		a || !(k in o) { o[k] = $0 }
		END { for (k in o) print o[k] }' |
	LC_ALL=C sort >stage1.list
cd ..

printf '%s\n' "$stamp" >.stamp
