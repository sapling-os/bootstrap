#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# makes cleanup.nsh, which rm's the stage0 sources off P1
set -Eeuo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

ESP_MT="${ESP_MT:-build/esp.img@@1048576}"
CLEANUP_SCRIPT=build/cleanup.nsh
ON_IMAGE=build/on_image.txt
rm -f "${ON_IMAGE}"
mdir -i "$ESP_MT" -b -/ ::/ | tac > "${ON_IMAGE}"

rm -f "${CLEANUP_SCRIPT}"

function rm_file() {
    printf '\\root\\bin\\rm %s\n' "${1}" >> "${CLEANUP_SCRIPT}"
}

while IFS= read -r line; do
    PARSED_LINE=${line:2}
    SPLIT="${PARSED_LINE:1}"
    SPLIT="${SPLIT//\// }"
    TOP="${SPLIT%% *}"

    if [[ "$TOP" == *.kaem || "$TOP" == tinycc || "$TOP" == linux-2.4.26 ||
        "$TOP" == pnut || -e "$SRC/stage0-uefi/${TOP}" ]]; then
        rm_file "$PARSED_LINE"
    fi
done < "${ON_IMAGE}"

rm_file "/cleanup.nsh"

mcopy -o -i "$ESP_MT" "${CLEANUP_SCRIPT}" ::/
rm -f "${CLEANUP_SCRIPT}"
rm -f "${ON_IMAGE}"
