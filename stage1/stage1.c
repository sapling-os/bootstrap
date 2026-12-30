/* SPDX-License-Identifier: GPL-3.0-or-later */
/* runs /mnt/esp/stage1/plan */
#define SYS_exit        1
#define SYS_fork        2
#define SYS_read        3
#define SYS_write       4
#define SYS_open        5
#define SYS_close       6
#define SYS_waitpid     7
#define SYS_unlink      10
#define SYS_execve      11
#define SYS_chdir       12
#define SYS_chmod       15
#define SYS_getpid      20
#define SYS_mount       21
#define SYS_access      33
#define SYS_sync        36
#define SYS_mkdir       39
#define SYS_dup2        63
#define SYS_symlink     83
#define SYS_reboot      88

#define O_RDONLY        0
#define O_WRONLY        1
#define O_CREAT         0100
#define O_TRUNC         01000
#define O_APPEND        02000
#define O_NOCTTY        0400
#define O_NONBLOCK      04000

#define X_OK            1
#define EEXIST          17
#define MS_RDONLY       1
#define MS_REMOUNT      32

#define LINUX_REBOOT_MAGIC1         0xfee1dead
#define LINUX_REBOOT_MAGIC2         0x28121969
#define LINUX_REBOOT_CMD_RESTART    0x01234567

#define MAX_ARGS        64
#define MAX_ENV         128
#define MAX_ENV_LEN     512
#define LINE_MAX        2048
#define OBJECTS_FILE    "/mnt/root/bootstrap/build/objects"
#define PATH_MAX        512

void *memset(void *dst, int c, unsigned int n) {
    unsigned char *p = (unsigned char *)dst;
    while (n--) *p++ = (unsigned char)c;
    return dst;
}

void *memcpy(void *dst, const void *src, unsigned int n) {
    unsigned char *d = (unsigned char *)dst;
    const unsigned char *s = (const unsigned char *)src;
    while (n--) *d++ = *s++;
    return dst;
}

int c_main(int argc, char **argv, char **envp);

__asm__(
    ".globl _start\n"
    "_start:\n"
    "    xor %ebp, %ebp\n"
    "    pop %esi\n"
    "    mov %esp, %ecx\n"
    "    lea 4(%ecx,%esi,4), %edx\n"
    "    and $-16, %esp\n"
    "    push %edx\n"
    "    push %ecx\n"
    "    push %esi\n"
    "    call c_main\n"
    "    mov %eax, %ebx\n"
    "    mov $1, %eax\n"
    "    int $0x80\n"
);

static inline int syscall0(int num) {
    int ret;
    __asm__ volatile ("int $0x80" : "=a"(ret) : "a"(num) : "memory");
    return ret;
}

static inline int syscall1(int num, int a1) {
    int ret;
    __asm__ volatile ("int $0x80" : "=a"(ret) : "a"(num), "b"(a1) : "memory");
    return ret;
}

static inline int syscall2(int num, int a1, int a2) {
    int ret;
    __asm__ volatile ("int $0x80" : "=a"(ret) : "a"(num), "b"(a1), "c"(a2) : "memory");
    return ret;
}

static inline int syscall3(int num, int a1, int a2, int a3) {
    int ret;
    __asm__ volatile ("int $0x80" : "=a"(ret) : "a"(num), "b"(a1), "c"(a2), "d"(a3) : "memory");
    return ret;
}

static inline int syscall5(int num, int a1, int a2, int a3, int a4, int a5) {
    int ret;
    __asm__ volatile ("int $0x80"
        : "=a"(ret)
        : "a"(num), "b"(a1), "c"(a2), "d"(a3), "S"(a4), "D"(a5)
        : "memory");
    return ret;
}

static int log_fd = -1;
static int serial_fd = -1;

static int str_len(const char *s) {
    int n = 0;
    while (s[n]) n++;
    return n;
}

static int str_eq(const char *a, const char *b) {
    while (*a && *b && *a == *b) { a++; b++; }
    return *a == *b;
}

static int str_starts_with(const char *s, const char *prefix) {
    while (*prefix) {
        if (*s++ != *prefix++) return 0;
    }
    return 1;
}

static void str_copy(char *dst, const char *src, int max) {
    int i = 0;
    while (i < max - 1 && src[i]) {
        dst[i] = src[i];
        i++;
    }
    dst[i] = '\0';
}

static void str_cat(char *dst, const char *src, int max) {
    int d = str_len(dst);
    int i = 0;
    while (d + i < max - 1 && src[i]) {
        dst[d + i] = src[i];
        i++;
    }
    dst[d + i] = '\0';
}

static void write_fd(int fd, const char *s) {
    int len = str_len(s);
    while (len > 0) {
        int w = syscall3(SYS_write, fd, (int)s, len);
        if (w <= 0) return;
        s += w;
        len -= w;
    }
}

static void out(const char *s) {
    write_fd(1, s);
    if (log_fd >= 0) write_fd(log_fd, s);
    if (serial_fd >= 0) write_fd(serial_fd, s);
}

static void out_num(int v) {
    char buf[16];
    int i = 0;
    if (v < 0) { out("-"); v = -v; }
    if (v == 0) { out("0"); return; }
    while (v > 0) { buf[i++] = (char)('0' + (v % 10)); v /= 10; }
    char tmp[2];
    tmp[1] = '\0';
    while (i--) { tmp[0] = buf[i]; out(tmp); }
}

static int path_exists(const char *path) {
    return syscall2(SYS_access, (int)path, 0) == 0;
}

static void write_file(const char *path, const char *text, int append) {
    int flags = O_WRONLY | O_CREAT | (append ? O_APPEND : O_TRUNC);
    int fd = syscall3(SYS_open, (int)path, flags, 0644);
    if (fd < 0) return;
    write_fd(fd, text);
    syscall1(SYS_close, fd);
}

static void log_open(void) {
    serial_fd = syscall3(SYS_open, (int)"/dev/ttyS0",
                         O_WRONLY | O_NOCTTY | O_NONBLOCK, 0);
    syscall2(SYS_mkdir, (int)"/mnt/esp/state", 0755);
    log_fd = syscall3(SYS_open, (int)"/mnt/esp/state/stage1.log",
                      O_WRONLY | O_CREAT | O_APPEND, 0644);
}

static void fail_run(const char *message) {
    out("STAGE1 FAILED: ");
    out(message);
    out("\n");
    write_file("/mnt/esp/state/stage1.failed", message, 0);
    write_file("/mnt/esp/state/stage1.failed", "\n", 1);
    syscall0(SYS_sync);
}

static char env_storage[MAX_ENV][MAX_ENV_LEN];
static char *env_ptrs[MAX_ENV + 1];
static int env_count = 0;

static void env_add(const char *kv, int replace) {
    const char *eq = 0;
    const char *p = kv;
    while (*p) {
        if (*p == '=') { eq = p; break; }
        p++;
    }
    if (!eq) return;
    int klen = (int)(eq - kv);
    if (replace) {
        for (int i = 0; i < env_count; i++) {
            int match = 1;
            for (int j = 0; j < klen; j++) {
                if (env_ptrs[i][j] != kv[j]) { match = 0; break; }
            }
            if (match && env_ptrs[i][klen] == '=') {
                str_copy(env_storage[i], kv, MAX_ENV_LEN);
                env_ptrs[i] = env_storage[i];
                return;
            }
        }
    }
    if (env_count < MAX_ENV) {
        str_copy(env_storage[env_count], kv, MAX_ENV_LEN);
        env_ptrs[env_count] = env_storage[env_count];
        env_count++;
        env_ptrs[env_count] = (char *)0;
    }
}

static const char *env_get(const char *key) {
    int klen = str_len(key);
    for (int i = 0; i < env_count; i++) {
        int match = 1;
        for (int j = 0; j < klen; j++) {
            if (env_ptrs[i][j] != key[j]) { match = 0; break; }
        }
        if (match && env_ptrs[i][klen] == '=') return env_ptrs[i] + klen + 1;
    }
    return 0;
}

static void env_init(char **parent) {
    if (parent) {
        for (int i = 0; parent[i] && env_count < MAX_ENV; i++) {
            env_add(parent[i], 0);
        }
    }
    if (!env_get("PATH")) {
        env_add("PATH=/mnt/root/bootstrap/bin:/bin:/sbin:/usr/bin:/usr/sbin", 0);
    }
}

static int run_argv(char **argv, int log_output) {
    int pid = syscall0(SYS_fork);
    if (pid == 0) {
        if (log_output && log_fd >= 0) {
            syscall2(SYS_dup2, log_fd, 1);
            syscall2(SYS_dup2, log_fd, 2);
        }
        syscall3(SYS_execve, (int)argv[0], (int)argv, (int)env_ptrs);
        write_fd(2, "exec failed: ");
        write_fd(2, argv[0]);
        write_fd(2, "\n");
        syscall1(SYS_exit, 127);
    }
    if (pid < 0) {
        out("fork failed\n");
        return 1;
    }
    int status = 0;
    while (syscall3(SYS_waitpid, pid, (int)&status, 0) != pid) {}
    if ((status & 0x7f) != 0) return 128 + (status & 0x7f);
    return (status >> 8) & 0xff;
}

static int resolve_and_run(char **argv, int log_output) {
    if (argv[0][0] == '/' || argv[0][0] == '.') {
        return run_argv(argv, log_output);
    }
    const char *path = env_get("PATH");
    if (!path) path = "/bin:/sbin:/usr/bin:/usr/sbin";
    while (*path) {
        char candidate[PATH_MAX];
        int clen = 0;
        while (path[clen] && path[clen] != ':') clen++;
        if (clen > 0 && clen < PATH_MAX - 2) {
            int i;
            for (i = 0; i < clen; i++) candidate[i] = path[i];
            candidate[clen] = '/';
            str_copy(candidate + clen + 1, argv[0], PATH_MAX - clen - 1);
            if (syscall2(SYS_access, (int)candidate, X_OK) == 0) {
                char *saved = argv[0];
                argv[0] = candidate;
                int r = run_argv(argv, log_output);
                argv[0] = saved;
                return r;
            }
        }
        path += clen;
        if (*path == ':') path++;
    }
    out("command not found: ");
    out(argv[0]);
    out("\n");
    return 127;
}

static int parse_args(char *line, char **argv, char *pool, int pool_max) {
    int argc = 0;
    int pos = 0;
    char *p = line;
    while (*p && argc < MAX_ARGS - 1) {
        while (*p == ' ' || *p == '\t' || *p == '\r') p++;
        if (!*p || *p == '#') break;
        argv[argc++] = &pool[pos];
        while (*p && *p != ' ' && *p != '\t' && *p != '\r') {
            if (*p == '\'' || *p == '"') {
                char q = *p++;
                while (*p && *p != q) {
                    if (pos < pool_max - 1) pool[pos++] = *p;
                    p++;
                }
                if (*p == q) p++;
            } else if (*p == '\\' && p[1]) {
                p++;
                if (pos < pool_max - 1) pool[pos++] = *p++;
            } else {
                if (pos < pool_max - 1) pool[pos++] = *p;
                p++;
            }
        }
        if (pos < pool_max) pool[pos++] = '\0';
    }
    argv[argc] = (char *)0;
    return argc;
}

static int exec_plan_file(const char *path);

/* lib/acl.c -> lib_acl.o */
static void object_name(const char *src, char *obj, int max) {
    int n = 0;
    int dot = -1;
    while (src[n] && n < max - 3) {
        obj[n] = src[n] == '/' ? '_' : src[n];
        if (src[n] == '/') dot = -1;
        if (src[n] == '.') dot = n;
        n++;
    }
    if (dot >= 0) n = dot;
    obj[n++] = '.';
    obj[n++] = 'o';
    obj[n] = '\0';
}

/* @1 = entry, @2 = its .o */
static int expand_arg(const char *arg, const char *entry, const char *obj,
                      char *pool, int pos, int max) {
    while (*arg) {
        const char *sub = 0;
        if (arg[0] == '@' && arg[1] == '1') sub = entry;
        if (arg[0] == '@' && arg[1] == '2') sub = obj;
        if (sub) {
            while (*sub) {
                if (pos >= max - 1) return -1;
                pool[pos++] = *sub++;
            }
            arg += 2;
        } else {
            if (pos >= max - 1) return -1;
            pool[pos++] = *arg++;
        }
    }
    pool[pos++] = '\0';
    return pos;
}

static int run_list_entry(const char *entry, const char *obj, char **tmpl) {
    char *argv[MAX_ARGS];
    char arg_pool[LINE_MAX];
    int pos = 0;
    int i;
    int rc;
    for (i = 0; tmpl[i]; i++) {
        argv[i] = &arg_pool[pos];
        pos = expand_arg(tmpl[i], entry, obj, arg_pool, pos, sizeof(arg_pool));
        if (pos < 0) {
            out("list command too long: "); out(entry); out("\n");
            return 1;
        }
    }
    argv[i] = (char *)0;
    rc = resolve_and_run(argv, 1);
    if (rc != 0) {
        out("command failed ("); out_num(rc); out(") for "); out(entry); out("\n");
        return 1;
    }
    return 0;
}

/* .o names end up in OBJECTS_FILE */
static int run_each(const char *path, char **tmpl) {
    int fd = syscall3(SYS_open, (int)path, O_RDONLY, 0);
    int objs;
    char entry[LINE_MAX];
    char obj[LINE_MAX];
    int pos = 0;
    int count = 0;
    int more = 1;
    char c;
    if (fd < 0) {
        out("cannot open list: "); out(path); out("\n");
        return 1;
    }
    objs = syscall3(SYS_open, (int)OBJECTS_FILE, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    while (more) {
        more = syscall3(SYS_read, fd, (int)&c, 1) == 1;
        if (more && c != ' ' && c != '\n') {
            if (pos < (int)sizeof(entry) - 1) entry[pos++] = c;
            continue;
        }
        if (pos == 0) continue;
        entry[pos] = '\0';
        pos = 0;
        object_name(entry, obj, sizeof(obj));
        if (run_list_entry(entry, obj, tmpl) != 0) {
            syscall1(SYS_close, fd);
            syscall1(SYS_close, objs);
            return 1;
        }
        write_fd(objs, obj);
        write_fd(objs, "\n");
        count++;
    }
    syscall1(SYS_close, fd);
    syscall1(SYS_close, objs);
    if (count == 0) {
        out("empty list: "); out(path); out("\n");
        return 1;
    }
    out("processed "); out_num(count); out(" entries from "); out(path); out("\n");
    return 0;
}

static int exec_plan_line(char *line) {
    char *argv[MAX_ARGS];
    char arg_pool[LINE_MAX];
    int argc = parse_args(line, argv, arg_pool, sizeof(arg_pool));
    if (argc == 0) return 0;
    if (str_eq(argv[0], "log")) {
        out("# ");
        for (int i = 1; i < argc; i++) {
            out(argv[i]);
            if (i + 1 < argc) out(" ");
        }
        out("\n");
        return 0;
    }
    if (str_eq(argv[0], "cd")) {
        if (argc < 2) return 1;
        if (syscall1(SYS_chdir, (int)argv[1]) < 0) {
            out("cd failed: "); out(argv[1]); out("\n");
            return 1;
        }
        return 0;
    }
    if (str_eq(argv[0], "set")) {
        for (int i = 1; i < argc; i++) env_add(argv[i], 1);
        return 0;
    }
    if (str_eq(argv[0], "mkdir")) {
        for (int i = 1; i < argc; i++) {
            int r = syscall2(SYS_mkdir, (int)argv[i], 0755);
            if (r < 0 && r != -EEXIST) {
                out("mkdir failed: "); out(argv[i]); out("\n");
                return 1;
            }
        }
        return 0;
    }
    if (str_eq(argv[0], "symlink")) {
        if (argc < 3) return 1;
        syscall1(SYS_unlink, (int)argv[2]);
        if (syscall2(SYS_symlink, (int)argv[1], (int)argv[2]) < 0) {
            out("symlink failed: "); out(argv[2]); out("\n");
            return 1;
        }
        return 0;
    }
    if (str_eq(argv[0], "write")) {
        if (argc < 3) return 1;
        char buf[LINE_MAX];
        buf[0] = '\0';
        for (int i = 2; i < argc; i++) {
            if (i > 2) str_cat(buf, " ", sizeof(buf));
            str_cat(buf, argv[i], sizeof(buf));
        }
        str_cat(buf, "\n", sizeof(buf));
        write_file(argv[1], buf, 0);
        return 0;
    }
    if (str_eq(argv[0], "run") || str_eq(argv[0], "runlog")) {
        if (argc < 2) return 1;
        int log_output = str_eq(argv[0], "runlog");
        int rc = resolve_and_run(&argv[1], log_output);
        if (rc != 0) {
            out("command failed ("); out_num(rc); out("): "); out(argv[1]); out("\n");
            return 1;
        }
        return 0;
    }
    if (str_eq(argv[0], "each")) {
        if (argc < 3) return 1;
        return run_each(argv[1], &argv[2]);
    }
    if (str_eq(argv[0], "include")) {
        if (argc < 2 || !path_exists(argv[1])) {
            out("missing plan include\n");
            return 1;
        }
        return exec_plan_file(argv[1]);
    }
    if (str_eq(argv[0], "reboot")) {
        syscall0(SYS_sync);
        out("Rebooting into Stage 2...\n");
        out("Everything is saved. If the computer does not restart by itself,\n"
            "hold the power button to turn it off, then boot from this disk again.\n");
        syscall1(SYS_chdir, (int)"/");
        if (log_fd >= 0) syscall1(SYS_close, log_fd);
        log_fd = -1;
        syscall5(SYS_mount, 0, (int)"/mnt/root", 0, MS_RDONLY | MS_REMOUNT, 0);
        syscall5(SYS_mount, 0, (int)"/mnt/esp", 0, MS_RDONLY | MS_REMOUNT, 0);
        syscall0(SYS_sync);
        syscall3(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2,
                 LINUX_REBOOT_CMD_RESTART);
        return 1;
    }
    out("unknown plan command: "); out(argv[0]); out("\n");
    return 1;
}

static int exec_plan_file(const char *path) {
    int fd = syscall3(SYS_open, (int)path, O_RDONLY, 0);
    if (fd < 0) {
        out("No Stage 1 plan at "); out(path); out("; staying in Stage 1 shell.\n");
        return 0;
    }
    char line[LINE_MAX];
    int pos = 0;
    char c;
    int result = 0;
    while (syscall3(SYS_read, fd, (int)&c, 1) == 1) {
        if (c == '\r') continue;
        if (c == '\n') {
            line[pos] = '\0';
            pos = 0;
            int r = exec_plan_line(line);
            if (r == 2) { result = 0; goto finish; }
            if (r != 0) { result = 1; goto finish; }
        } else if (pos < (int)sizeof(line) - 1) {
            line[pos++] = c;
        }
    }
    if (pos > 0) {
        line[pos] = '\0';
        int r = exec_plan_line(line);
        if (r != 0 && r != 2) result = 1;
    }
finish:
    syscall1(SYS_close, fd);
    return result;
}

static int mount_partition(const char *dev, const char *dir, const char *fstype) {
    int r = syscall5(SYS_mount, (int)dev, (int)dir, (int)fstype, 0, (int)0);
    return r == 0;
}

/* same disk as P1 */
static int mount_p2(void) {
    char buf[LINE_MAX];
    char *argv[MAX_ARGS];
    char pool[LINE_MAX];
    int fd = syscall3(SYS_open, (int)"/proc/mounts", O_RDONLY, 0);
    int n;
    int i;
    int start = 0;
    if (fd < 0) return 0;
    n = syscall3(SYS_read, fd, (int)buf, sizeof(buf) - 1);
    syscall1(SYS_close, fd);
    if (n <= 0) return 0;
    buf[n] = '\0';
    for (i = 0; i < n; i++) {
        int len = 0;
        if (buf[i] != '\n') continue;
        buf[i] = '\0';
        if (parse_args(&buf[start], argv, pool, sizeof(pool)) > 1 &&
            str_eq(argv[1], "/mnt/esp")) {
            while (argv[0][len]) len++;
            if (len < 2 || argv[0][len - 1] != '1') return 0;
            argv[0][len - 1] = '2';
            return mount_partition(argv[0], "/mnt/root", "ext2");
        }
        start = i + 1;
    }
    return 0;
}

int c_main(int argc, char **argv, char **envp) {
    (void)argc; (void)argv;
    env_init(envp);

    if (!path_exists("/mnt/esp/metadata/disk-sig")) {
        out("Stage 1: P1 is not mounted at /mnt/esp\n");
        return 1;
    }

    log_open();
    out("\n=== Stage 1 runner starting ===\n");

    if (path_exists("/mnt/esp/state/stage1.failed")) {
        out("Stage 1 previously failed; refusing automatic retry.\n");
        out("Inspect /mnt/esp/state/stage1.log and remove stage1.failed to retry.\n");
        return 1;
    }

    syscall2(SYS_mkdir, (int)"/mnt/root", 0755);
    if (!mount_p2()) {
        fail_run("could not mount P2 at /mnt/root");
        return 1;
    }
    out("Mounted P2 at /mnt/root\n");

    if (!path_exists("/mnt/esp/sources/sources.manifest")) {
        fail_run("missing source manifest on P1");
        return 1;
    }
    out("Source manifest present on P1\n");

    if (!path_exists("/mnt/esp/stage1/plan")) {
        out("No Stage 1 plan installed; leaving Stage 1 console available.\n");
        syscall0(SYS_sync);
        return 0;
    }

    out("Executing /mnt/esp/stage1/plan\n");
    int rc = exec_plan_file("/mnt/esp/stage1/plan");
    if (rc != 0) {
        if (!path_exists("/mnt/esp/state/stage1.failed")) {
            fail_run("Stage 1 plan failed");
        }
        syscall0(SYS_sync);
        out("Stage 1 data synced.\n");
        return 1;
    }
    out("=== Stage 1 plan finished ===\n");
    syscall0(SYS_sync);
    out("Stage 1 data synced.\n");
    return 0;
}
