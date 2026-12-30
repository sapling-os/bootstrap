#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -Eeuo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

matches() {
	[[ "$(sha256sum "$1" | cut -d' ' -f1)" == "$2" ]]
}

mkdir -p "$CACHE"
while IFS=$'\t' read -r name version url sha256 archive dest strip; do
	[[ -n "$name" && "$name" != \#* ]] || continue
	if [[ -z "$strip" || ! "$archive" =~ ^[[:alnum:]_.+-]+$ ]]; then
		echo "invalid manifest entry: $name" >&2
		exit 1
	fi
	[[ "$sha256" != unpinned ]] || continue
	if [[ ! "$sha256" =~ ^[0-9a-f]{64}$ ]]; then
		echo "invalid SHA-256 for $name: $sha256" >&2
		exit 1
	fi

	file="$CACHE/$archive"
	if [[ ! -f "$file" ]]; then
		echo "Downloading $name $version..." >&2
		curl -fL --retry 3 --output "$file.part" "$url"
		if ! matches "$file.part" "$sha256"; then
			rm -f "$file.part"
			echo "SHA-256 mismatch for $name from $url" >&2
			exit 1
		fi
		mv "$file.part" "$file"
	elif ! matches "$file" "$sha256"; then
		echo "SHA-256 mismatch for $file; remove it and retry" >&2
		exit 1
	fi
done <"$MANIFEST"
