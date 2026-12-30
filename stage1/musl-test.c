/* SPDX-License-Identifier: GPL-3.0-or-later */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <utime.h>

int main(int argc, char **argv)
{
    char b[128];
    struct stat sb;
    int st, i;
    char *q;
    pid_t p;

    snprintf(b, sizeof b, "%.17g %Lf %lld", strtod("0.1", 0),
             strtold("1.25", 0), 123456789012LL);
    puts(b);
    if (strcmp(b, "0.10000000000000001 1.250000 123456789012")) return 1;
    p = fork();
    if (p < 0) return 2;
    if (!p) _exit(7);
    if (waitpid(p, &st, 0) != p || WEXITSTATUS(st) != 7) return 3;
    for (i = 1; i < 24; i++) {
        q = malloc(1 << i);
        if (!q) return 4;
        memset(q, i, 1 << i);
        free(q);
    }
    if (stat("/", &sb) || !S_ISDIR(sb.st_mode)) return 5;
    if (argc > 1) {
        /* 2.4 has no utimensat */
        struct utimbuf ut = { 1000000000, 1000000001 };
        FILE *f = fopen(argv[1], "w");
        if (!f || fclose(f)) return 6;
        if (utime(argv[1], &ut) || stat(argv[1], &sb)) return 7;
        if (sb.st_mtime != 1000000001 || utime(argv[1], 0)) return 8;
        unlink(argv[1]);
    }
    puts("musl smoke test passed");
    return 0;
}
