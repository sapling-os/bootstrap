#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -Eeuo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

GNU=https://ftp.gnu.org/gnu/
GNU_MIRROR="${GNU_MIRROR:-https://mirrors.kernel.org/gnu/}"

matches() {
	[[ "$(sha256sum "$1" | cut -d' ' -f1)" == "$2" ]]
}

# reads "url archive" lines; one curl, so connections get reused
download() {
	sort | while read -r url archive; do
		printf 'url = "%s"\noutput = "%s"\n' "$url" "$CACHE/$archive.part"
	done | curl -fL --connect-timeout 15 --speed-limit 1000 --speed-time 30 \
		-w '%{stderr}%{http_code} %{url}\n' "$@" -K - || true
}

# keep finished downloads, drop the rest
collect() {
	local archive part
	for archive in "${!urls[@]}"; do
		part="$CACHE/$archive.part"
		[[ -f "$part" ]] || continue
		if matches "$part" "${sums[$archive]}"; then
			mv "$part" "$CACHE/$archive"
			unset "urls[$archive]"
		else
			echo "incomplete or SHA-256 mismatch: $archive" >&2
			rm -f "$part"
		fi
	done
}

# missing archives with a url starting with $1, which is replaced by $2
missing() {
	local archive
	for archive in "${!urls[@]}"; do
		[[ "${urls[$archive]}" != "$1"* ]] || echo "$2${urls[$archive]#"$1"} $archive"
	done
}

declare -A urls=() sums=()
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
		urls[$archive]="$url"
		sums[$archive]="$sha256"
	elif ! matches "$file" "$sha256"; then
		echo "SHA-256 mismatch for $file; remove it and retry" >&2
		exit 1
	fi
done <"$MANIFEST"

collect
list="$(missing "$GNU" "$GNU")"
if [[ -n "$list" ]]; then
	download --fail-early <<<"$list"
	collect
	list="$(missing "$GNU" "$GNU_MIRROR")"
	if [[ -n "$list" ]]; then
		echo "$GNU failed, trying $GNU_MIRROR" >&2
		download --retry 3 <<<"$list"
		collect
	fi
fi
list="$(missing "" "" | grep -vF "$GNU" || true)"
if [[ -n "$list" ]]; then
	download --retry 3 <<<"$list"
	collect
fi

if ((${#urls[@]})); then
	echo "could not download:" >&2
	printf '  %s\n' "${urls[@]}" >&2
	exit 1
fi
