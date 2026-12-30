/* SPDX-License-Identifier: GPL-3.0-or-later */
#include <stdio.h>
#include <string.h>
#include "blake3.h"

int main(int argc, char **argv) {
    static unsigned char buf[1 << 16];
    int bad = 0;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--")) continue;
        FILE *f = strcmp(argv[i], "-") ? fopen(argv[i], "rb") : stdin;
        if (!f) { perror(argv[i]); bad = 1; continue; }
        blake3_hasher h;
        unsigned char out[BLAKE3_OUT_LEN];
        size_t n;
        blake3_hasher_init(&h);
        while ((n = fread(buf, 1, sizeof buf, f)) > 0) blake3_hasher_update(&h, buf, n);
        if (ferror(f)) { perror(argv[i]); bad = 1; fclose(f); continue; }
        fclose(f);
        blake3_hasher_finalize(&h, out, sizeof out);
        for (size_t k = 0; k < sizeof out; k++) printf("%02x", out[k]);
        printf("  %s\n", argv[i]);
    }
    return bad;
}
