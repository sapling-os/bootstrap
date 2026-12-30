# SPDX-License-Identifier: GPL-3.0-or-later
cd "$(dirname "${BASH_SOURCE[0]}")/.."
MANIFEST="${SOURCES_MANIFEST:-sources.manifest}"
CACHE="${SOURCES_CACHE:-build/cache}"
SRC=build/src

# $2 if set, else ../name if unpinned, else nothing
local_project() {
	if [[ -n "$2" ]]; then
		printf '%s\n' "$2"
	elif awk -F'\t' -v n="$1" '$1 == n && $4 == "unpinned" { f = 1 } END { exit !f }' "$MANIFEST"; then
		echo "$1 is not pinned; using ../$1" >&2
		printf '%s\n' "../$1"
	fi
}

project() {
	local dir
	dir="$(local_project "$@")"
	dir="${dir:-$SRC/$1}"
	if [[ ! -d "$dir" ]]; then
		echo "$1 not found at $dir" >&2
		return 1
	fi
	printf '%s\n' "$dir"
}

find_ovmf() { # CODE or VARS
	local override="OVMF_$1" file
	for file in ${!override:+"${!override}"} \
		/usr/share/edk2/x64/OVMF_"$1".4m.fd \
		/usr/share/edk2-ovmf/x64/OVMF_"$1".4m.fd \
		/usr/share/OVMF/OVMF_"$1"_4M.fd \
		/usr/share/edk2/OvmfX64/OVMF_"$1"_4M.qcow2 \
		/usr/share/edk2/ovmf/OVMF_"$1".fd; do
		if [[ -f "$file" ]]; then
			printf '%s\n' "$file"
			return 0
		fi
	done
	echo "OVMF_$1 not found; install edk2-ovmf or set OVMF_$1" >&2
	return 1
}
