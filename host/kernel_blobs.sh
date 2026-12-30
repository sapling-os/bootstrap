#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# repack just the wifi/net bits of linux-firmware, prints the tarball path
set -Eeuo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

VERSION=20261224
SHA256=c87e3991a53c78308c1eaa96d2ccf546980593eb09831fdba0a100acde37500c
NAME="linux-firmware-$VERSION"
URL="https://cdn.kernel.org/pub/linux/kernel/firmware/$NAME.tar.xz"
BLOBS=build/blobs
OUT="$BLOBS/kernel-blobs-$VERSION.tar.xz"

# keep in sync with linux7.fragment
WANTED='^(intel/iwlwifi/|iwlwifi-|ath9k_htc/|ath10k/|ath11k/|ath12k/|htc_|carl9170|rtlwifi/|rtw88/|rtw89/|rtl_nic/|mediatek/(mt76|mt79|WIFI_)|mt76|rt[0-9]+\.bin|brcm/brcmfmac|cypress/)'

mkdir -p "$BLOBS"
if [[ ! -f "$OUT" ]]; then
	if ! echo "$SHA256  $BLOBS/$NAME.tar.xz" | sha256sum -c --status 2>/dev/null; then
		echo "Downloading $NAME (about 600 MB)..." >&2
		curl -fL --retry 3 -o "$BLOBS/$NAME.tar.xz.part" "$URL"
		mv "$BLOBS/$NAME.tar.xz.part" "$BLOBS/$NAME.tar.xz"
		if ! echo "$SHA256  $BLOBS/$NAME.tar.xz" | sha256sum -c --status; then
			echo "$NAME.tar.xz does not match its SHA-256; removing it" >&2
			rm -f "$BLOBS/$NAME.tar.xz"
			exit 1
		fi
	fi
	echo "Packing the network firmware..." >&2
	work="$(mktemp -d "$BLOBS/work.XXXXXX")"
	trap 'rm -rf "$work"' EXIT
	mkdir "$work/all" "$work/out"
	tar xf "$BLOBS/$NAME.tar.xz" -C "$work/all" --strip-components=1 --no-same-owner

	sed -nE 's/^(File|RawFile): *"?([^"]*[^" ])"? *$/\2/p' "$work/all/WHENCE" |
		grep -E "$WANTED" | sort -u >"$work/files"
	(cd "$work/all" && cp -r -t ../out WHENCE LICEN[CS]E* &&
		tr '\n' '\0' <../files | xargs -0 cp --parents -t ../out)
	sed -nE 's/^Link: *"?([^"]*[^" ])"? *-> *(.*[^ ]) *$/\1\t\2/p' "$work/all/WHENCE" |
		while IFS=$'\t' read -r link target; do
			[[ "$link" =~ $WANTED ]] || continue
			mkdir -p "$work/out/$(dirname "$link")"
			ln -sf "$target" "$work/out/$link"
		done
	# dangling links
	find "$work/out" -xtype l -delete
	tar cf - -C "$work/out" --owner=0 --group=0 --sort=name . |
		xz -T0 >"$OUT.part"
	mv "$OUT.part" "$OUT"
fi
echo "$PWD/$OUT"
