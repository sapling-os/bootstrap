#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -Eeuo pipefail

. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

ESP_IMAGE="${ESP_IMAGE:-build/esp.img}"
ESP_OFFSET_SECTORS=2048
ESP_OFFSET_BYTES=$((ESP_OFFSET_SECTORS * 512))
ESP_MT="${ESP_IMAGE}@@${ESP_OFFSET_BYTES}"
export ESP_IMAGE ESP_MT

# sparse, write_usb grows P3 later
IMG_SIZE_MIB="${IMG_SIZE_MIB:-65536}"
P1_SIZE_MIB="${P1_SIZE_MIB:-2048}"
P2_SIZE_MIB="${P2_SIZE_MIB:-8192}"
DISK_SIG="${DISK_SIG:-0x5a504c4e}"

for value in "$IMG_SIZE_MIB" "$P1_SIZE_MIB" "$P2_SIZE_MIB"; do
	if [[ ! "$value" =~ ^[0-9]+$ || "$value" -lt 1 ]]; then
		echo "partition/image sizes must be positive integers (MiB)" >&2
		exit 1
	fi
done
if [[ ! "$DISK_SIG" =~ ^0[xX][0-9a-fA-F]{1,8}$ ]]; then
	echo "DISK_SIG must be a 32-bit hex value such as 0x5a504c4e" >&2
	exit 1
fi

P1_START_MIB=1
P2_START_MIB=$((P1_START_MIB + P1_SIZE_MIB))
P3_START_MIB=$((P2_START_MIB + P2_SIZE_MIB))
if [[ "$IMG_SIZE_MIB" -le $((P3_START_MIB + 256)) ]]; then
	echo "image is too small for the requested partition sizes" >&2
	echo "IMG_SIZE_MIB=$IMG_SIZE_MIB P1_SIZE_MIB=$P1_SIZE_MIB P2_SIZE_MIB=$P2_SIZE_MIB" >&2
	exit 1
fi
P3_SIZE_MIB=$((IMG_SIZE_MIB - P3_START_MIB))

P1_START_SECTORS=$((P1_START_MIB * 2048))
P1_SIZE_SECTORS=$((P1_SIZE_MIB * 2048))
P2_START_SECTORS=$((P2_START_MIB * 2048))
P2_SIZE_SECTORS=$((P2_SIZE_MIB * 2048))
P3_START_SECTORS=$((P3_START_MIB * 2048))

bash host/pull_sources.sh
bash host/prepare_sources.sh
LINUX="$(project linux-2.4-uefi "${LINUX_SRC:-}")"
BUDBOOT="$(project budboot "${BUDBOOT_SRC:-}")"
GRAFT="$(project graft "${GRAFT_SRC:-}")"
RECIPES="$(project graft-recipes "${GRAFT_RECIPES_SRC:-}")"

mkdir -p build
rm -f "$ESP_IMAGE"

truncate -s "${IMG_SIZE_MIB}M" "$ESP_IMAGE"

# P1 esp+sources, P2 root, P3 work
printf 'label: dos\nlabel-id: %s\nunit: sectors\n\nstart=%s, size=%s, type=ef\nstart=%s, size=%s, type=83\nstart=%s, type=83\n' \
	"$DISK_SIG" \
	"$P1_START_SECTORS" "$P1_SIZE_SECTORS" \
	"$P2_START_SECTORS" "$P2_SIZE_SECTORS" \
	"$P3_START_SECTORS" |
	sfdisk -q "$ESP_IMAGE"
# needs the size or mkfs.vfat eats the whole image
mkfs.vfat -F 32 -s 8 -n ESP --offset="$ESP_OFFSET_SECTORS" "$ESP_IMAGE" \
	"$((P1_SIZE_MIB * 1024))"

make_empty_fs() {
	local fstype="$1"
	local label="$2"
	local size_mib="$3"
	local start_mib="$4"
	local tmp

	tmp="$(mktemp "${TMPDIR:-/tmp}/sapling-part.XXXXXX")"
	trap 'rm -f "$tmp"' RETURN
	truncate -s "${size_mib}M" "$tmp"
	if [[ "$fstype" == "ext2" ]]; then
		mke2fs -q -t ext2 -b 4096 -L "$label" -F "$tmp"
	else
		mke2fs -q -t ext4 -b 4096 -L "$label" -F "$tmp"
	fi
	dd if="$tmp" of="$ESP_IMAGE" bs=1M seek="$start_mib" \
		conv=notrunc,sparse status=none
	rm -f "$tmp"
	trap - RETURN
}
make_empty_fs ext2 SAPLING_ROOT "$P2_SIZE_MIB" "$P2_START_MIB"
make_empty_fs ext4 SAPLING_WORK "$P3_SIZE_MIB" "$P3_START_MIB"

# random junk for /bin/init, stage0 overwrites it with the real one
INITRD_WORK="$(mktemp -d "${TMPDIR:-/tmp}/sapling-initrd.XXXXXX")"
trap 'rm -rf "$INITRD_WORK"' EXIT
mkdir -p "$INITRD_WORK/root/bin" "$INITRD_WORK/root/dev" "$INITRD_WORK/root/etc"
dd if=/dev/urandom of="$INITRD_WORK/root/bin/init" bs=1024 count=256 status=none
cp stage1/rc "$INITRD_WORK/root/etc/rc"
chmod 0755 "$INITRD_WORK/root/etc/rc"
dd if=/dev/zero of="$INITRD_WORK/initrd" bs=1M count=8 status=none
if ! mke2fs -q -t ext2 -b 1024 -I 128 -F -d "$INITRD_WORK/root" "$INITRD_WORK/initrd"; then
	echo "could not create the ext2 initrd template" >&2
	exit 1
fi
if ! debugfs -w "$INITRD_WORK/initrd" >/dev/null <<EOF
sif /bin/init mode 0100755
cd /dev
mknod console c 5 1
sif console mode 020666
mknod ttyS0 c 4 64
sif ttyS0 mode 020666
mknod tty0 c 4 0
sif tty0 mode 020666
mknod hda b 3 0
sif hda mode 060600
mknod hda1 b 3 1
sif hda1 mode 060600
mknod hda2 b 3 2
sif hda2 mode 060600
mknod hda3 b 3 3
sif hda3 mode 060600
mknod hda4 b 3 4
sif hda4 mode 060600
mknod sda b 8 0
sif sda mode 060600
mknod sda1 b 8 1
sif sda1 mode 060600
mknod sda2 b 8 2
sif sda2 mode 060600
mknod sda3 b 8 3
sif sda3 mode 060600
mknod sda4 b 8 4
sif sda4 mode 060600
quit
EOF
then
	echo "could not initialize the ext2 initrd template" >&2
	exit 1
fi
INITRD_INODE="$(debugfs -R 'stat /bin/init' "$INITRD_WORK/initrd" 2>/dev/null | sed -n 's/^Inode: \([0-9][0-9]*\).*/\1/p')"
if [[ -z "$INITRD_INODE" ]]; then
	echo "could not find the reserved initrd /bin/init inode" >&2
	exit 1
fi
printf '%s\n' "$INITRD_INODE" > "$INITRD_WORK/initrd.inode"
if ! mcopy -o -i "$ESP_MT" "$INITRD_WORK/initrd" ::/initrd ||
	! mcopy -o -i "$ESP_MT" "$INITRD_WORK/initrd.inode" ::/initrd.inode; then
	echo "could not add the initrd template to esp.img" >&2
	exit 1
fi
rm -rf "$INITRD_WORK"
trap - EXIT

# -s for recursive, ::/ means root of the default image (gotta love backwards compatibility)
echo "Copying sources into $ESP_IMAGE..." >&2
mcopy -s -o -i "$ESP_MT" stage0/* "$LINUX/kernel_build.kaem" ::/
mcopy -s -o -i "$ESP_MT" "$SRC/tinycc" ::/
mmd -i "$ESP_MT" ::/pnut
mcopy -o -i "$ESP_MT" "$SRC"/pnut/{pnut,x86,exe,elf,env,debug}.c ::/pnut/
mcopy -s -o -i "$ESP_MT" "$SRC/pnut/portable_libc" ::/pnut/
mcopy -s -o -i "$ESP_MT" "$SRC"/stage0-uefi/* ::/
mcopy -s -o -i "$ESP_MT" "$SRC/linux-2.4.26" ::/
mmd -i "$ESP_MT" ::/budboot
for file in "$BUDBOOT"/src/*; do
	[[ "${file##*/}" == nob.* ]] || mcopy -o -i "$ESP_MT" "$file" ::/budboot/
done

mmd -i "$ESP_MT" ::/sources ::/sources/archives ::/sources/patches ::/metadata \
	::/stage1 ::/stage2 ::/graft ::/recipes

mcopy -o -i "$ESP_MT" "$MANIFEST" ::/sources/sources.manifest
cache_files=()
while IFS=$'\t' read -r name _ _ sha256 archive _; do
	[[ -n "$name" && "$name" != \#* && "$sha256" != unpinned ]] || continue
	cache_files+=("$CACHE/$archive")
done <"$MANIFEST"
mcopy -o -i "$ESP_MT" "${cache_files[@]}" ::/sources/archives/
mcopy -s -o -i "$ESP_MT" patches/* ::/sources/patches/
mcopy -s -o -i "$ESP_MT" stage1/* ::/stage1/
mcopy -s -o -i "$ESP_MT" stage2/* ::/stage2/
mcopy -s -o -i "$ESP_MT" "$GRAFT"/graft/{Cargo.toml,Cargo.lock,src,completions} ::/graft/
mcopy -o -i "$ESP_MT" "$RECIPES"/*.graft ::/recipes/

DISK_SIG_RAW="${DISK_SIG#0[xX]}"
DISK_SIG_RAW="$(printf '%08x' "0x$DISK_SIG_RAW")"
META_WORK="$(mktemp -d "${TMPDIR:-/tmp}/sapling-meta.XXXXXX")"
trap 'rm -rf "$META_WORK"' EXIT
printf '%s\n' "$DISK_SIG_RAW" > "$META_WORK/disk-sig"
printf '%s-02\n' "$DISK_SIG_RAW" > "$META_WORK/partuuid-p2"
printf '%s-03\n' "$DISK_SIG_RAW" > "$META_WORK/partuuid-p3"
printf 'P1=%sM@%sM\nP2=%sM@%sM\nP3=%sM@%sM\n' \
	"$P1_SIZE_MIB" "$P1_START_MIB" \
	"$P2_SIZE_MIB" "$P2_START_MIB" \
	"$P3_SIZE_MIB" "$P3_START_MIB" > "$META_WORK/partitions"
mcopy -o -i "$ESP_MT" "$META_WORK/disk-sig" "$META_WORK/partuuid-p2" \
	"$META_WORK/partuuid-p3" "$META_WORK/partitions" ::/metadata/
rm -rf "$META_WORK"
trap - EXIT

# for stage1
for tree in stage0-uefi tinycc pnut linux-2.4.26 musl-1.1.24 make-3.82; do
	mcopy -s -o -i "$ESP_MT" "$SRC/$tree" ::/sources/
done

bash host/cleanup_script.sh
