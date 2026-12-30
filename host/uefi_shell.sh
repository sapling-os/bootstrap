# SPDX-License-Identifier: GPL-3.0-or-later
# source common.sh first
UEFI_SHELL=""
NO_UEFI_SHELL=0
SHELL_FILE=""
SHELL_SOURCE=""
SHELL_TMP=""
SHELL_RAW=""
SEVENZ=""

remove_shell_tmp() {
	rm -f ${SHELL_TMP:+"$SHELL_TMP"} ${SHELL_RAW:+"$SHELL_RAW"}
}

is_efi_application() {
	local file="$1"
	local description

	[[ -s "$file" ]] || return 1
	[[ "$(head -c 2 "$file" 2>/dev/null)" == "MZ" ]] || return 1
	if command -v file >/dev/null 2>&1; then
		description="$(file -b "$file" 2>/dev/null || true)"
		[[ "$description" == *"EFI"* && "$description" == *"application"* ]] || return 1
	fi
	return 0
}

extract_shell_from_firmware() {
	local firmware="$1"
	local output="$2"
	local entry

	[[ -n "$SEVENZ" ]] || return 1
	if ! entry="$("$SEVENZ" l "$firmware" 2>/dev/null | awk '/VOLUME\/Shell\/.*\.efi$/ { if (entry == "") entry = $NF } END { print entry }')"; then
		return 1
	fi
	[[ -n "$entry" ]] || return 1
	if ! "$SEVENZ" x -so "$firmware" "$entry" > "$output" 2>/dev/null; then
		return 1
	fi
	is_efi_application "$output"
}

resolve_uefi_shell() {
	local packaged_shell="/usr/share/edk2-shell/x64/Shell.efi"
	local candidates=()
	local candidate

	if [[ $NO_UEFI_SHELL -eq 1 ]]; then
		return 0
	fi

	if [[ -n "$UEFI_SHELL" ]]; then
		if ! is_efi_application "$UEFI_SHELL"; then
			echo "Not a valid UEFI EFI application: $UEFI_SHELL" >&2
			exit 1
		fi
		SHELL_FILE="$UEFI_SHELL"
		SHELL_SOURCE="$UEFI_SHELL"
		return 0
	fi

	if [[ -f "$packaged_shell" ]] && is_efi_application "$packaged_shell"; then
		SHELL_FILE="$packaged_shell"
		SHELL_SOURCE="$packaged_shell"
		return 0
	fi

	SEVENZ="$(command -v 7z 2>/dev/null || command -v 7za 2>/dev/null || true)"

	for candidate in \
		/usr/share/edk2/x64/OVMF.4m.fd \
		/usr/share/edk2/x64/OVMF_CODE.4m.fd \
		/usr/share/edk2-ovmf/x64/OVMF.4m.fd \
		/usr/share/edk2-ovmf/x64/OVMF_CODE.4m.fd \
		/usr/share/ovmf/x64/OVMF.4m.fd \
		/usr/share/ovmf/x64/OVMF_CODE.4m.fd \
		/usr/share/OVMF/OVMF.4m.fd \
		/usr/share/OVMF/OVMF_CODE.4m.fd \
		/usr/share/OVMF/OVMF_CODE_4M.fd \
		/usr/share/edk2/OvmfX64/OVMF_CODE_4M.qcow2 \
		/usr/share/ovmf/OVMF_CODE_4M.fd; do
		[[ -f "$candidate" ]] && candidates+=("$candidate")
	done

	if command -v pacman >/dev/null 2>&1; then
		while IFS= read -r candidate; do
			[[ -f "$candidate" ]] && candidates+=("$candidate")
		done < <(pacman -Ql edk2-ovmf 2>/dev/null | awk '{print $2}' | grep -E '/OVMF.*\.(fd|qcow2)$' || true)
	fi

	if [[ ${#candidates[@]} -gt 0 && -n "$SEVENZ" ]]; then
		SHELL_TMP="$(mktemp "${TMPDIR:-/tmp}/sapling-shell.XXXXXX")"
		for candidate in "${candidates[@]}"; do
			if [[ "$candidate" == *.qcow2 ]]; then
				command -v qemu-img >/dev/null 2>&1 || continue
				SHELL_RAW="$(mktemp "${TMPDIR:-/tmp}/sapling-ovmf.XXXXXX")"
				if qemu-img convert -O raw "$candidate" "$SHELL_RAW" 2>/dev/null &&
					extract_shell_from_firmware "$SHELL_RAW" "$SHELL_TMP"; then
					SHELL_FILE="$SHELL_TMP"
					SHELL_SOURCE="$candidate"
					rm -f "$SHELL_RAW"
					SHELL_RAW=""
					return 0
				fi
				rm -f "$SHELL_RAW"
				SHELL_RAW=""
			elif extract_shell_from_firmware "$candidate" "$SHELL_TMP"; then
				SHELL_FILE="$SHELL_TMP"
				SHELL_SOURCE="$candidate"
				return 0
			fi
		done
		rm -f "$SHELL_TMP"
		SHELL_TMP=""
	fi

	echo "Could not find a UEFI Shell to install on the USB." >&2
	echo "Provide one with --uefi-shell PATH, or use --no-uefi-shell." >&2
	if [[ -z "$SEVENZ" ]]; then
		echo "7z is required to extract the shell from OVMF (install p7zip)." >&2
	fi
	exit 1
}

# so first boot runs startup.nsh
add_boot_shell() {
	mmd -i "$1@@1048576" ::/EFI 2>/dev/null || true
	mmd -i "$1@@1048576" ::/EFI/BOOT 2>/dev/null || true
	if ! mcopy -o -i "$1@@1048576" "$SHELL_FILE" ::/EFI/BOOT/BOOTX64.EFI ||
		! mcopy -o -i "$1@@1048576" stage0/startup.nsh ::/EFI/BOOT/startup.nsh; then
		echo "Failed to add the UEFI Shell to $1." >&2
		exit 1
	fi
}
