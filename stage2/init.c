/* SPDX-License-Identifier: GPL-3.0-or-later */
#define SYS_read        0
#define SYS_write       1
#define SYS_open        2
#define SYS_close       3
#define SYS_mkdir       83
#define SYS_uname       63
#define SYS_fork        57
#define SYS_execve      59
#define SYS_wait4       61
#define SYS_reboot      169
#define SYS_pause       34
#define SYS_sync        162
#define SYS_ioctl       16
#define SYS_dup2        33
#define SYS_nanosleep   35
#define SYS_symlink     88
#define SYS_setsid      112
#define SYS_stat        4
#define SYS_readlink    89
#define O_RDWR          2
#define TIOCSCTTY       0x540E

#define O_RDONLY        0
#define O_WRONLY        1
#define O_CREAT         0100
#define O_TRUNC         01000

#define LINUX_REBOOT_MAGIC1         0xfee1dead
#define LINUX_REBOOT_MAGIC2         0x28121969
#define LINUX_REBOOT_CMD_RESTART    0x01234567
#define LINUX_REBOOT_CMD_POWER_OFF  0x4321fedc

#define MAX_ARGS        32
#define LINE_MAX        512

struct utsname {
    char sysname[65];
    char nodename[65];
    char release[65];
    char version[65];
    char machine[65];
    char domainname[65];
};

void *memset(void *dst, int c, unsigned long n) {
    unsigned char *p = (unsigned char *)dst;
    while (n--) *p++ = (unsigned char)c;
    return dst;
}

int c_main(long argc, char **argv, char **envp);

__asm__(
    ".globl _start\n"
    "_start:\n"
    "    xor %rbp, %rbp\n"
    "    mov (%rsp), %rdi\n"
    "    lea 8(%rsp), %rsi\n"
    "    lea 16(%rsp,%rdi,8), %rdx\n"
    "    and $-16, %rsp\n"
    "    call c_main\n"
    "    mov %eax, %edi\n"
    "    mov $60, %eax\n"
    "    syscall\n"
);

static inline long syscall0(long n) {
    long r;
    __asm__ volatile ("syscall" : "=a"(r) : "a"(n) : "rcx", "r11", "memory");
    return r;
}

static inline long syscall1(long n, long a1) {
    long r;
    __asm__ volatile ("syscall" : "=a"(r) : "a"(n), "D"(a1) : "rcx", "r11", "memory");
    return r;
}

static inline long syscall2(long n, long a1, long a2) {
    long r;
    __asm__ volatile ("syscall" : "=a"(r) : "a"(n), "D"(a1), "S"(a2) : "rcx", "r11", "memory");
    return r;
}

static inline long syscall3(long n, long a1, long a2, long a3) {
    long r;
    __asm__ volatile ("syscall" : "=a"(r) : "a"(n), "D"(a1), "S"(a2), "d"(a3) : "rcx", "r11", "memory");
    return r;
}

__asm__(
    ".globl sapling_syscall4\n"
    "sapling_syscall4:\n"
    "    mov %rdi, %rax\n"
    "    mov %rsi, %rdi\n"
    "    mov %rdx, %rsi\n"
    "    mov %rcx, %rdx\n"
    "    mov %r8, %r10\n"
    "    syscall\n"
    "    ret\n"
    ".globl sapling_syscall5\n"
    "sapling_syscall5:\n"
    "    mov %rdi, %rax\n"
    "    mov %rsi, %rdi\n"
    "    mov %rdx, %rsi\n"
    "    mov %rcx, %rdx\n"
    "    mov %r8, %r10\n"
    "    mov %r9, %r8\n"
    "    syscall\n"
    "    ret\n"
);

extern long sapling_syscall4(long n, long a1, long a2, long a3, long a4);
extern long sapling_syscall5(long n, long a1, long a2, long a3, long a4, long a5);

static long syscall4(long n, long a1, long a2, long a3, long a4) {
    return sapling_syscall4(n, a1, a2, a3, a4);
}

static long syscall5(long n, long a1, long a2, long a3, long a4, long a5) {
    return sapling_syscall5(n, a1, a2, a3, a4, a5);
}

static int serial_fd = -1;

static long slen(const char *s) {
    long n = 0;
    while (s[n]) n++;
    return n;
}

static int seq(const char *a, const char *b) {
    while (*a && *b && *a == *b) { a++; b++; }
    return *a == *b;
}

static void scopy(char *dst, const char *src, int max) {
    int i = 0;
    while (i < max - 1 && src[i]) {
        dst[i] = src[i];
        i++;
    }
    dst[i] = '\0';
}

static void wfd(int fd, const char *s) {
    long len = slen(s);
    while (len > 0) {
        long w = syscall3(SYS_write, fd, (long)s, len);
        if (w <= 0) return;
        s += w;
        len -= w;
    }
}

static void out(const char *s) {
    wfd(1, s);
    if (serial_fd > 1) wfd(serial_fd, s);
}

static void out_num(long v) {
    char buf[24];
    int i = 0;
    if (v < 0) { out("-"); v = -v; }
    if (v == 0) { out("0"); return; }
    while (v > 0) { buf[i++] = (char)('0' + (v % 10)); v /= 10; }
    char t[2];
    t[1] = '\0';
    while (i--) { t[0] = buf[i]; out(t); }
}

static void mkdir_p(const char *path) {
    syscall2(SYS_mkdir, (long)path, 0755);
}

static int try_mount_dev(const char *dev, const char *dir, const char *fstype) {
    long r = syscall5(165, (long)dev, (long)dir, (long)fstype, 0, 0);
    return r == 0;
}

static int put_num(char *dst, unsigned long v) {
    char t[24];
    int n = 0, i = 0;
    do { t[n++] = (char)('0' + v % 10); v /= 10; } while (v);
    while (n) dst[i++] = t[--n];
    return i;
}

/* partition on the same disk as / */
static int boot_partition(char part, char *dev, int max) {
    unsigned long st[32];
    char path[64];
    char link[256];
    if (syscall2(SYS_stat, (long)"/", (long)st) < 0) return 0;
    unsigned long d = st[0];
    scopy(path, "/sys/dev/block/", sizeof(path));
    int n = (int)slen(path);
    n += put_num(path + n, (d >> 8) & 0xfff);
    path[n++] = ':';
    n += put_num(path + n, (d & 0xff) | ((d >> 12) & 0xfff00));
    path[n] = '\0';
    long len = syscall3(SYS_readlink, (long)path, (long)link, sizeof(link) - 1);
    if (len <= 0) return 0;
    link[len] = '\0';
    int base = 0;
    for (int i = 0; link[i]; i++) if (link[i] == '/') base = i + 1;
    if (link[len - 1] != '2') return 0;
    link[len - 1] = part;
    scopy(dev, "/dev/", max);
    scopy(dev + 5, link + base, max - 5);
    return 1;
}

static int mount_part(const char *dev, const char *dir, const char *fstype) {
    if (!try_mount_dev(dev, dir, fstype)) return 0;
    out("Mounted "); out(dev); out(" at "); out(dir);
    out(" ("); out(fstype); out(")\n");
    return 1;
}

static void write_file(const char *path, const char *text) {
    long fd = syscall3(SYS_open, (long)path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) return;
    wfd((int)fd, text);
    syscall1(SYS_close, fd);
}

static void uname_out(void) {
    struct utsname u;
    if (syscall1(SYS_uname, (long)&u) == 0) {
        out(u.sysname); out(" "); out(u.release); out(" "); out(u.machine); out("\n");
    }
}

static void do_power(long cmd) {
    syscall0(SYS_sync);
    syscall4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, cmd, 0);
}

static char g_env_storage[4][128];
static char *g_envp[5];
static int g_envc = 0;

static void env_add(const char *kv) {
    if (g_envc >= 4) return;
    scopy(g_env_storage[g_envc], kv, 128);
    g_envp[g_envc] = g_env_storage[g_envc];
    g_envc++;
    g_envp[g_envc] = 0;
}

static int parse_args(char *line, char **argv, char *pool, int poolmax) {
    int argc = 0;
    int pos = 0;
    char *p = line;
    while (*p && argc < MAX_ARGS - 1) {
        while (*p == ' ' || *p == '\t' || *p == '\r') p++;
        if (!*p) break;
        argv[argc++] = &pool[pos];
        while (*p && *p != ' ' && *p != '\t' && *p != '\r') {
            if (pos < poolmax - 1) pool[pos++] = *p;
            p++;
        }
        if (pos < poolmax) pool[pos++] = '\0';
    }
    argv[argc] = 0;
    return argc;
}

static int run_external(char **argv) {
    long pid = syscall0(SYS_fork);
    if (pid == 0) {
        syscall3(SYS_execve, (long)argv[0], (long)argv, (long)g_envp);
        wfd(2, "exec failed: ");
        wfd(2, argv[0]);
        wfd(2, "\n");
        syscall1(60, 127);
    }
    if (pid < 0) return 1;
    int status = 0;
    while (syscall4(SYS_wait4, pid, (long)&status, 0, 0) != pid) {}
    if ((status & 0x7f) != 0) return 128 + (status & 0x7f);
    return (status >> 8) & 0xff;
}

static int shell(void) {
    char line[LINE_MAX];
    int pos = 0;
    out("\nSTAGE2 SEED SHELL\n");
    out("Type 'help' for commands.\n");
    for (;;) {
        out("stage2# ");
        char c;
        long n;
        while ((n = syscall3(SYS_read, 0, (long)&c, 1)) == 1) {
            if (c == '\r') continue;
            if (c == '\n') break;
            if (c == 8 || c == 127) {
                if (pos > 0) { pos--; out("\b \b"); }
                continue;
            }
            if (pos < (int)sizeof(line) - 1) {
                line[pos++] = c;
                char tmp[2]; tmp[0] = c; tmp[1] = '\0'; out(tmp);
            }
        }
        if (n <= 0) {
            syscall0(SYS_pause);
            continue;
        }
        line[pos] = '\0';
        pos = 0;
        char *argv[MAX_ARGS];
        char pool[LINE_MAX];
        int argc = parse_args(line, argv, pool, sizeof(pool));
        if (argc == 0) continue;
        if (seq(argv[0], "help")) {
            out("help  echo  uname  reboot  poweroff  exit  <external command>\n");
        } else if (seq(argv[0], "echo")) {
            for (int i = 1; i < argc; i++) {
                if (i > 1) out(" ");
                out(argv[i]);
            }
            out("\n");
        } else if (seq(argv[0], "uname")) {
            uname_out();
        } else if (seq(argv[0], "reboot")) {
            out("Rebooting...\n");
            do_power(LINUX_REBOOT_CMD_RESTART);
        } else if (seq(argv[0], "poweroff")) {
            out("Powering off...\n");
            do_power(LINUX_REBOOT_CMD_POWER_OFF);
        } else if (seq(argv[0], "exit")) {
            out("PID 1 cannot exit (use reboot/poweroff)\n");
        } else {
            int rc = run_external(argv);
            if (rc != 0) {
                out("command returned ");
                out_num(rc);
                out("\n");
            }
        }
    }
    return 0;
}

static long spawn_shell(const char *tty) {
    long pid = syscall0(SYS_fork);
    if (pid != 0) return pid;
    syscall0(SYS_setsid);
    long fd = syscall3(SYS_open, (long)tty, O_RDWR, 0);
    if (fd < 0) syscall1(60, 1);
    syscall3(SYS_ioctl, fd, TIOCSCTTY, 0);
    syscall2(SYS_dup2, fd, 0);
    syscall2(SYS_dup2, fd, 1);
    syscall2(SYS_dup2, fd, 2);
    if (fd > 2) syscall1(SYS_close, fd);
    char *sh[] = { "/bin/bash", "-i", (char *)0 };
    syscall3(SYS_execve, (long)sh[0], (long)sh, (long)g_envp);
    syscall1(60, 127);
    return 0;
}

/* gives up on a tty if its shell keeps dying */
static void supervise(void) {
    const char *ttys[2];
    long pids[2];
    int tries[2];
    ttys[0] = "/dev/tty1"; ttys[1] = "/dev/ttyS0";
    for (int i = 0; i < 2; i++) { tries[i] = 0; pids[i] = spawn_shell(ttys[i]); }
    for (;;) {
        int status = 0;
        long pid = syscall4(SYS_wait4, -1, (long)&status, 0, 0);
        long delay[2];
        delay[0] = 1; delay[1] = 0;
        if (pid < 0) {
            syscall0(SYS_pause);
            continue;
        }
        for (int i = 0; i < 2; i++) {
            if (pid != pids[i]) continue;
            pids[i] = 0;
            if (++tries[i] > 20) continue;
            syscall2(SYS_nanosleep, (long)delay, 0);
            pids[i] = spawn_shell(ttys[i]);
        }
    }
}

static int path_exists(const char *path) {
    long fd = syscall2(SYS_open, (long)path, 0);
    if (fd < 0) return 0;
    syscall1(SYS_close, fd);
    return 1;
}

int c_main(long argc, char **argv, char **envp) {
    (void)argc; (void)argv; (void)envp;

    serial_fd = (int)syscall3(SYS_open, (long)"/dev/ttyS0", O_WRONLY, 0);
    env_add("PATH=/bin:/sbin:/usr/bin:/usr/sbin");
    env_add("HOME=/root");
    env_add("TERM=linux");

    mkdir_p("/proc");
    mkdir_p("/sys");
    mkdir_p("/dev");
    mkdir_p("/run");
    mkdir_p("/mnt");
    mkdir_p("/mnt/esp");
    mkdir_p("/work");

    syscall5(165, (long)"proc", (long)"/proc", (long)"proc", 0, 0);
    syscall5(165, (long)"sysfs", (long)"/sys", (long)"sysfs", 0, 0);
    syscall5(165, (long)"devtmpfs", (long)"/dev", (long)"devtmpfs", 0, 0);

    mkdir_p("/dev/pts");
    mkdir_p("/dev/shm");
    syscall5(165, (long)"devpts", (long)"/dev/pts", (long)"devpts", 0, 0);
    syscall5(165, (long)"tmpfs", (long)"/dev/shm", (long)"tmpfs", 0, 0);
    syscall5(165, (long)"tmpfs", (long)"/run", (long)"tmpfs", 0, 0);
    syscall2(SYS_symlink, (long)"/proc/self/fd", (long)"/dev/fd");

    char dev[64];
    int esp_ok = boot_partition('1', dev, sizeof(dev)) &&
                 mount_part(dev, "/mnt/esp", "vfat");
    int work_ok = boot_partition('3', dev, sizeof(dev)) &&
                  mount_part(dev, "/work", "ext4");

    out("\n============================================\n");
    out("STAGE2 READY: x86_64 init (built in Stage 1) reached\n");
    out("P1 sources: ");
    out(esp_ok ? "mounted at /mnt/esp" : "NOT mounted");
    out("\nP3 workspace: ");
    out(work_ok ? "mounted at /work" : "NOT mounted");
    out("\n");
    uname_out();
    out("============================================\n");

    write_file("/run/stage2.ready", "stage2 ready\n");
    if (esp_ok) write_file("/mnt/esp/state/stage2.ready", "stage2 ready\n");
    syscall0(SYS_sync);

    if (path_exists("/bin/bash")) {
        if (path_exists("/mnt/esp/stage2/rc.sh")) {
            char *rc[] = { "/bin/bash", "/mnt/esp/stage2/rc.sh", (char *)0 };
            int r = run_external(rc);
            out("Stage 2 script exited with status "); out_num(r); out("\n");
            syscall0(SYS_sync);
        }
        supervise();
    }
    return shell();
}
