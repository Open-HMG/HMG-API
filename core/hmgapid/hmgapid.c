/*
 * hmgapid: HMG-API's root daemon, and its client (same binary).
 *
 *   hmgapid daemon          start the daemon (needs full root)
 *   hmgapid boot            the boot hook: returns at once; detached, starts the daemon
 *                           if none runs, and the first call each boot runs ROOTDIR/boot.sh
 *   hmgapid <op> [args...]  ask the daemon; prints its output, exits with its code
 *
 * Started from the boot hook (init's flash_recovery / qb_runtime), so it has
 * full capabilities. Clients are unprivileged: they connect to the abstract
 * Unix socket "@hmgapid", and the daemon checks who they are (SO_PEERCRED):
 *
 *   uid 0 (root), 2000 (shell/adb)  every op, including sh and remount
 *   the hmgapi.app package's uid    the HMG-API ops below (not sh)
 *   uid 1000 (system)               profile, profile-event (HMG-API's profile watcher in system_server)
 *   anyone else                     ping, version
 *
 * HMG-API ops: mods, enable <id>, disable <id>, setting-get <id>,
 * setting-set <id> <json> [<profile>], setting list|get|set|reset (one setting by key, docs/settings.md),
 * log, reboot [--gear-unknown-ok] (only in P, never while an HMG-API install or uninstall runs or
 * when the next start would run no zygote),
 * engine <plan|apply|keep|restore|
 * status|recover> (the patch engine, run as root with app_process and the
 * runtime jar). Root ops: sh <command>, remount rw|ro, wifi iface ... and wifi dhd ... (a hotspot
 * next to the car's Wi-Fi client: an extra interface, the driver's flow control).
 *
 * Started from NEMESIS's daemon (native/su.c, util.c), with what reviewing it
 * turned up fixed:
 *   - any uid got root (sockets 0666, peer uid only logged): ops are per uid
 *   - pidfile "already running" check could match an unrelated process with
 *     the same pid and start time: the socket name is the single-instance lock
 *   - umask 0 made every file world-writable: umask 077, explicit modes
 *   - /system remounted rw at every start and left rw: only on request
 *   - output buffered until exit and silently cut at 512 KB: streamed frames
 *   - no limits: a silent client held a forked worker forever: request
 *     timeout, at most MAX_WORKERS at once
 *   - started from adb it ran with adbd's capability set (no remount, no
 *     DAC override): refuses to start without full root
 *
 * Wire format (little-endian): request "LFD1", u32 argc, then argc x
 * (u32 len, bytes). Response frames: 'O' u32 len bytes (output), then
 * 'X' u32 exit code.
 *
 * Freestanding for ARM (no libc, raw syscalls), like lpatch.
 * AGPL-3.0-or-later; parts derived from NEMESIS (AGPL-3.0, xwtk).
 */
typedef unsigned long ul;
typedef unsigned int u32;
typedef unsigned short u16;
typedef unsigned char u8;
typedef long sl;

/* The release (Engine.java's HMGAPI_VERSION): build.sh passes it, so a release changes one file. */
#ifndef VERSION
#error "VERSION isn't set: build with core/hmgapid/build.sh"
#endif

#ifndef ROOTDIR
#define ROOTDIR "/data/hmgapi"
#endif
/* Safe mode while this file is there: no mod's service runs (HMG-API's own do), and the
 * engine publishes every mod as off (no apps, no network rules); the zygote wrapper and the
 * runtime load no mod's hooks. `engine safe on|off`, or the file by hand. */
#define SAFEFILE ROOTDIR "/SAFE"
/* A service's log: LOG_MAX, then .1, checked as its output comes in; at most LOG_RATE bytes
 * of it kept in each LOG_WINDOW seconds, the rest left out (a loop that logs must not fill
 * /data or wear the flash). */
#ifndef LOG_MAX
#define LOG_MAX (256 * 1024)
#endif
#ifndef LOG_RATE
#define LOG_RATE (256 * 1024)
#endif
#ifndef LOG_WINDOW
#define LOG_WINDOW 60
#endif
#define MOD_NICE 10   /* mods' services: nice 10 and the lowest best-effort I/O priority, unless the mod asks for normal */
#ifndef SH
#define SH "/system/bin/sh"
#endif
#ifndef LOGCAT
#define LOGCAT "/system/bin/logcat"
#endif
#ifndef REBOOT
#define REBOOT "/system/bin/reboot"
#endif
#ifndef PACKAGES_LIST
#define PACKAGES_LIST "/data/system/packages.list"
#endif
#ifndef SOCK_NAME
#define SOCK_NAME "hmgapid"
#endif
#ifndef GETPROP
#define GETPROP "/system/bin/getprop"
#endif
#ifndef BOOTMARK
#define BOOTMARK "/dev/.hmgapi-boot"   /* tmpfs: empty again at every boot */
#endif
#ifndef INSTALL_LOCK
#define INSTALL_LOCK "/dev/.hmgapi-install"   /* tmpfs: a running install.sh or uninstall.sh (lib.sh, install_lock) */
#endif
#ifndef PROCDIR
#define PROCDIR "/proc"
#endif
#ifndef USBROOT
#define USBROOT ""
#endif
#ifndef VEHICLE_SOCK
#define VEHICLE_SOCK "hmgapi-vehicle"   /* HMG-API's vehicle service (hmgapi.vehicle.Hub) */
#endif
#ifndef SYSTEM_UID
#define SYSTEM_UID 1000   /* system_server: HMG-API's driver profile watcher (hmgapi.hook.ProfileWatch) */
#endif
#ifndef SHELL_UID
#define SHELL_UID 2000
#endif
/* mods' services run with this group (no Android AID uses it): the firewall keeps
 * mods off the car's cellular link by it (state/net.rules, hmgapi.engine.HomeWifi) */
#define MOD_GID 2950
#define HOME_GID 2951   /* the same, and home Wi-Fi */
#ifndef APP_PROCESS
#define APP_PROCESS "/system/bin/app_process"
#endif
#ifndef SYSTEMDIR
#define SYSTEMDIR "/system"   /* what zygote_lost reads (the tests: a fake /system) */
#endif
#define WIFI_CLIENT SYSTEMDIR "/etc/permissions/android.hardware.wifi.xml"   /* the car's Wi-Fi client feature (HomeWifi.CLIENT) */
#ifndef ENGINE_JAR
#define ENGINE_JAR "/system/framework/hmgapi-hook.jar"
#endif
#define APP_PACKAGE "hmgapi.app"
#define LOGFILE ROOTDIR "/hmgapid.log"
#define MAX_ARGS 16
#define MAX_ARG (64 * 1024)
#define MAX_REQ (128 * 1024)
#define MAX_WORKERS 8
#define REQ_TIMEOUT 30

/* ---------------- syscalls ---------------- */
static sl sys6(sl n, sl a, sl b, sl c, sl d, sl e, sl f)
{
    register sl r7 asm("r7") = n; register sl r0 asm("r0") = a;
    register sl r1 asm("r1") = b; register sl r2 asm("r2") = c;
    register sl r3 asm("r3") = d; register sl r4 asm("r4") = e;
    register sl r5 asm("r5") = f;
    asm volatile("svc 0" : "+r"(r0) : "r"(r7), "r"(r1), "r"(r2), "r"(r3), "r"(r4), "r"(r5) : "memory");
    return r0;
}
#define S0(n) sys6(n, 0, 0, 0, 0, 0, 0)
#define S1(n, a) sys6(n, (sl)(a), 0, 0, 0, 0, 0)
#define S2(n, a, b) sys6(n, (sl)(a), (sl)(b), 0, 0, 0, 0)
#define S3(n, a, b, c) sys6(n, (sl)(a), (sl)(b), (sl)(c), 0, 0, 0)
#define S4(n, a, b, c, d) sys6(n, (sl)(a), (sl)(b), (sl)(c), (sl)(d), 0, 0)
#define S5(n, a, b, c, d, e) sys6(n, (sl)(a), (sl)(b), (sl)(c), (sl)(d), (sl)(e), 0)

#define x_exit(c) do { S1(248, c); for (;;) ; } while (0)   /* exit_group */
#define x_fork() S0(2)
#define x_read(fd, b, n) S3(3, fd, b, n)
#define x_write(fd, b, n) S3(4, fd, b, n)
#define x_open(p, f, m) S3(5, p, f, m)
#define x_close(fd) S1(6, fd)
#define x_lseek(fd, o, w) S3(19, fd, o, w)   /* EABI 19, as OABI */
#define x_unlink(p) S1(10, p)
#define x_execve(p, a, e) S3(11, p, a, e)
/* time(2) (13) is OABI only: an EABI kernel (the head units) answers -ENOSYS. clock_gettime (263) is there. */
#define x_clock_gettime(c, ts) S2(263, c, ts)
static long clock_sec(int clk)
{
    struct { sl sec, nsec; } ts = { 0, 0 };
    if (x_clock_gettime(clk, &ts) < 0) return 0;
    return ts.sec;
}
#define x_time() clock_sec(1)        /* CLOCK_MONOTONIC: timers and backoff (a clock set after boot can't stall them) */
#define x_walltime() clock_sec(0)    /* CLOCK_REALTIME: the log */
#define x_chmod(p, m) S2(15, p, m)
#define x_getpid() S0(20)
#define x_mount(s, t, f, fl, d) S5(21, s, t, f, fl, d)
#define x_alarm(s) S1(27, s)
#define x_kill(p, s) S2(37, p, s)
#define x_rename(a, b) S2(38, a, b)
#define x_mkdir(p, m) S2(39, p, m)
#define x_pipe(fds) S1(42, fds)
#define x_ioctl(fd, r, a) S3(54, fd, r, a)
#define x_umask(m) S1(60, m)
#define x_dup2(a, b) S2(63, a, b)
#define x_setsid() S0(66)
#define x_setitimer(w, v, o) S3(104, w, v, o)
#define x_wait4(p, st, o) S4(114, p, st, o, 0)
#define x_fsync(fd) S1(118, fd)
#define x_flock(fd, op) S2(143, fd, op)
#define x_poll(f, n, t) S3(168, f, n, t)
#define x_sigaction(s, a, o) S4(174, s, a, o, 8)
#define x_getdents64(fd, b, n) S3(217, fd, b, n)
#define x_socket(d, t, p) S3(281, d, t, p)
#define x_bind(fd, a, l) S3(282, fd, a, l)
#define x_connect(fd, a, l) S3(283, fd, a, l)
#define x_listen(fd, n) S2(284, fd, n)
#define x_accept(fd) S3(285, fd, 0, 0)
#define x_setsockopt(fd, l, o, v, n) S5(294, fd, l, o, v, n)
#define x_getsockopt(fd, l, o, v, n) S5(295, fd, l, o, v, n)
#define x_umount2(t, f) S2(52, t, f)
#define x_nanosleep(r, m) S2(162, r, m)
#define x_stat64(p, st) S2(195, p, st)
#define x_chdir(p) S1(12, p)
#define x_geteuid() S0(201)
#define x_setgroups(n, l) S2(206, n, l)
#define x_setresuid(a, b, c) S3(208, a, b, c)
#define x_setresgid(a, b, c) S3(210, a, b, c)
#define x_chown(p, u, g) S3(212, p, u, g)
#define x_setpriority(w, who, v) S3(97, w, who, v)   /* EABI 97 */
#define x_ioprio_set(w, who, v) S3(314, w, who, v)   /* EABI 314 */
#define x_fchmod(fd, m) S2(94, fd, m)
#define x_fchown(fd, u, g) S3(207, fd, u, g)   /* fchown32 */
#define MS_BIND 4096
#define MNT_DETACH 2

#define O_RDONLY 0
#define O_WRONLY 1
#define O_RDWR 2
#define O_CREAT 0100
#define O_EXCL 0200
#define O_TRUNC 01000
#define O_APPEND 02000
#define O_DIRECTORY 040000
#define O_NOFOLLOW 0100000   /* ARM's value */
#define O_CLOEXEC 02000000
#define EINTR 4
#define EADDRINUSE 98
#define ECONNREFUSED 111
#define ENOENT 2
#define SIGKILL 9
#define SIGPIPE 13
#define SIGTERM 15
#define SIGALRM 14
#define WNOHANG 1
#define POLLIN 1
#define MS_RDONLY 1
#define MS_NOSUID 2
#define MS_NODEV 4
#define MS_NOEXEC 8
#define MS_REMOUNT 32
#define BLKROSET 0x125d

/* ---------------- small helpers ---------------- */
static ul slen(const char *s) { ul n = 0; while (s[n]) n++; return n; }
static int seq(const char *a, const char *b) { while (*a && *a == *b) a++, b++; return *a == *b; }
static int spre(const char *s, const char *p) { while (*p && *s == *p) s++, p++; return !*p; }
static void mcpy(void *d, const void *s, ul n) { u8 *a = d; const u8 *b = s; while (n--) *a++ = *b++; }
static void mset(void *d, int c, ul n) { u8 *a = d; while (n--) *a++ = (u8)c; }
static const char *sstr(const char *h, const char *n)
{
    ul k = slen(n);
    for (; *h; h++) { ul i = 0; while (i < k && h[i] == n[i]) i++; if (i == k) return h; }
    return 0;
}

static int wall(int fd, const void *b, ul n)
{
    const u8 *p = b;
    while (n) {
        sl r = x_write(fd, p, n);
        if (r == -EINTR) continue;
        if (r <= 0) return -1;
        p += r; n -= (ul)r;
    }
    return 0;
}
static int rall(int fd, void *b, ul n)
{
    u8 *p = b;
    while (n) {
        sl r = x_read(fd, p, n);
        if (r == -EINTR) continue;
        if (r <= 0) return -1;
        p += r; n -= (ul)r;
    }
    return 0;
}
static void out(int fd, const char *s) { wall(fd, s, slen(s)); }

/* fixed-size line builder */
typedef struct { char b[512]; ul n; } line_t;
static void lput(line_t *l, const char *s) { while (*s && l->n < sizeof l->b - 2) l->b[l->n++] = *s++; l->b[l->n] = 0; }
static void lnum(line_t *l, sl v)
{
    char t[12]; int i = 0;
    if (v < 0) { lput(l, "-"); v = -v; }
    do t[i++] = (char)('0' + v % 10); while ((v /= 10) && i < 11);
    while (i) { char c[2] = { t[--i], 0 }; lput(l, c); }
}

/* ---------------- log ---------------- */
/* hmgapid.log: LOG_MAX, then .1 (the old .1 goes). One far past the cap grew before it had one
 * (older releases never rotated it): emptied, not kept as .1, so /data gets the room back now.
 * Returns that old size, 0 otherwise. */
static long long log_room(void)
{
    unsigned long long st[16];
    if (x_stat64(LOGFILE, st) != 0 || (long long)st[6] < LOG_MAX) return 0;   /* st_size at 48 */
    if ((long long)st[6] > 2LL * LOG_MAX) { x_unlink(LOGFILE); return (long long)st[6]; }
    x_rename(LOGFILE, LOGFILE ".1");
    return 0;
}

static void logline(const char *a, const char *b, sl n1, const char *c)
{
    line_t l; sl fd;
    long long big = log_room();
    l.n = 0; l.b[0] = 0;
    if (big) { lput(&l, "[hmgapid] this log was "); lnum(&l, (sl)(big >> 10)); lput(&l, " KB: emptied\n"); }
    lnum(&l, x_walltime()); lput(&l, " ");
    lput(&l, a);
    if (b) { lput(&l, " "); lput(&l, b); }
    if (n1 != -1) { lput(&l, " "); lnum(&l, n1); }
    if (c) { lput(&l, " "); lput(&l, c); }
    lput(&l, "\n");
    fd = x_open(LOGFILE, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0600);
    if (fd < 0) return;
    wall((int)fd, l.b, l.n);
    x_close(fd);
}

/* ---------------- frames ---------------- */
static int frame(int fd, char type, const void *data, u32 n)
{
    u8 h[5];
    h[0] = (u8)type; h[1] = (u8)n; h[2] = (u8)(n >> 8); h[3] = (u8)(n >> 16); h[4] = (u8)(n >> 24);
    if (wall(fd, h, 5)) return -1;
    return n ? wall(fd, data, n) : 0;
}
static int say(int fd, const char *s) { return frame(fd, 'O', s, (u32)slen(s)); }
static int done(int fd, int code)
{
    u8 c[4] = { (u8)code, (u8)(code >> 8), (u8)(code >> 16), (u8)(code >> 24) };
    return frame(fd, 'X', c, 4);
}

/* ---------------- socket ---------------- */
struct sun { unsigned short family; char path[108]; };
static int sockaddr_of(struct sun *a, const char *name)
{
    mset(a, 0, sizeof *a);
    a->family = 1;   /* AF_UNIX, abstract: path[0] = 0 */
    mcpy(a->path + 1, name, slen(name));
    return 2 + 1 + (int)slen(name);
}

static int sockaddr(struct sun *a)
{
    return sockaddr_of(a, SOCK_NAME);
}

/* ---------------- who is asking ---------------- */
struct ucred { int pid; u32 uid; u32 gid; };

/* A package's line in packages.list ("<package> <uid> <debug> <data dir> <seinfo> <gids>", as
   Android 4.4 writes it): its uid, and its gids (comma list or "none") into gids[] when given (a
   line that ends before them: none); -1 if it's not there. */
static int read_small(const char *p, char *buf, ul cap);
static int pkg_uid(const char *pkg, u32 *gids, int *ngids)
{
    static char buf[64 * 1024];
    sl fd = x_open(PACKAGES_LIST, O_RDONLY | O_CLOEXEC, 0), n, i = 0;
    ul k = slen(pkg);
    if (ngids) *ngids = 0;
    if (fd < 0) return -1;
    n = x_read(fd, buf, sizeof buf - 1);
    x_close(fd);
    if (n <= 0) return -1;
    buf[n] = 0;
    while (i < n) {
        char *ln = buf + i;
        sl e = i;
        while (e < n && buf[e] != '\n') e++;
        buf[e] = 0;
        if (spre(ln, pkg) && ln[k] == ' ') {
            int uid = 0, f;
            char *p = ln + k + 1;
            while (*p >= '0' && *p <= '9') uid = uid * 10 + (*p++ - '0');
            for (f = 0; f < 3 && *p; f++) { while (*p == ' ') p++; while (*p && *p != ' ') p++; }   /* past debug, data dir, seinfo: at the gids */
            while (*p == ' ') p++;
            while (gids && ngids && *p >= '0' && *p <= '9' && *ngids < 16) {
                u32 g = 0;
                while (*p >= '0' && *p <= '9') g = g * 10 + (u32)(*p++ - '0');
                gids[(*ngids)++] = g;
                if (*p == ',') p++;
            }
            return uid > 0 ? uid : -1;
        }
        i = e + 1;
    }
    return -1;
}

static int app_uid(void) { return pkg_uid(APP_PACKAGE, 0, 0); }

/* The mod whose app (state/apps.txt: "<package> <mod>", enabled mods only) runs as uid. */
static char g_mod[72];
static int mod_of_uid(u32 uid)
{
    static char apps[8192];
    char *p;
    if (read_small(ROOTDIR "/state/apps.txt", apps, sizeof apps) <= 0) return 0;
    for (p = apps; *p; ) {
        char *e = p, *sp = 0;
        while (*e && *e != '\n') { if (*e == ' ' && !sp) sp = e; e++; }
        if (sp) {
            char pkg[160];
            ul n = (ul)(sp - p);
            if (n < sizeof pkg) {
                mcpy(pkg, p, n); pkg[n] = 0;
                if (pkg_uid(pkg, 0, 0) == (int)uid) {
                    ul m = (ul)(e - sp - 1);
                    if (m && m < sizeof g_mod) { mcpy(g_mod, sp + 1, m); g_mod[m] = 0; return 1; }
                }
            }
        }
        p = *e ? e + 1 : e;
    }
    return 0;
}

/* A mod's service (or a process it started): every service runs in its own session
   (setsid), so the caller's session id is a running service's pid (state/services.status). */
static int mod_of_pid(int pid)
{
    static char st[8192];
    char p[48], stat[512], *q, *r;
    int k, sid = 0;
    line_t l;
    l.n = 0; l.b[0] = 0;
    lput(&l, "/proc/"); lnum(&l, pid); lput(&l, "/stat");
    mcpy(p, l.b, l.n + 1);
    if (read_small(p, stat, sizeof stat) <= 0) return 0;
    q = stat; r = 0;
    for (; *q; q++) if (*q == ')') r = q;   /* after "pid (comm)": comm may hold spaces */
    if (!r) return 0;
    q = r + 1;
    for (k = 0; k < 3 && *q; k++) { while (*q == ' ') q++; while (*q && *q != ' ') q++; }   /* past state ppid pgrp, to the session */
    while (*q == ' ') q++;
    while (*q >= '0' && *q <= '9') sid = sid * 10 + (*q++ - '0');
    if (sid <= 0 || read_small(ROOTDIR "/state/services.status", st, sizeof st) <= 0) return 0;
    for (q = st; *q; ) {   /* "<mod> <name> <state> <pid> <fails>" */
        char *e = q, *f[5];
        int n = 0, v = 0;
        while (*e && *e != '\n') e++;
        if (*e) *e++ = 0;
        while (n < 5 && *q) { f[n++] = q; while (*q && *q != ' ') q++; if (*q) *q++ = 0; }
        if (n == 5) {
            char *d = f[3];
            while (*d >= '0' && *d <= '9') v = v * 10 + (*d++ - '0');
            if (v == sid && seq(f[2], "running") && slen(f[0]) < sizeof g_mod) { mcpy(g_mod, f[0], slen(f[0]) + 1); return 1; }
        }
        q = e;
    }
    return 0;
}

enum { WHO_OTHER, WHO_MOD, WHO_APP, WHO_ROOT, WHO_SYSTEM };
static int who(u32 uid, int pid)
{
    int a;
    g_mod[0] = 0;
    if (uid == 0 || uid == SHELL_UID) { mod_of_pid(pid); return WHO_ROOT; }   /* a root service: g_mod for whoami */
    if (mod_of_pid(pid)) return WHO_MOD;   /* before uid 1000: a mod's "user": "system" service is the mod */
    if (uid == SYSTEM_UID) return WHO_SYSTEM;   /* system_server's profile watcher (and other system apps) */
    a = app_uid();
    if (a >= 0 && (u32)a == uid) return WHO_APP;
    return mod_of_uid(uid) ? WHO_MOD : WHO_OTHER;
}

/* ---------------- ops ---------------- */
static int valid_id(const char *id)
{
    ul n = slen(id), i;
    if (n == 0 || n > 64 || id[0] == '.' || seq(id, "hmgapi")) return 0;
    for (i = 0; i < n; i++) {
        char c = id[i];
        if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.')) return 0;
    }
    return 1;
}

static void path3(char *dst, ul cap, const char *a, const char *b, const char *c)
{
    ul n = 0;
    const char *parts[3] = { a, b, c };
    int k;
    for (k = 0; k < 3; k++) {
        const char *s = parts[k];
        while (s && *s && n < cap - 1) dst[n++] = *s++;
    }
    dst[n] = 0;
}

static int exists(const char *p) { sl fd = x_open(p, O_RDONLY | O_CLOEXEC, 0); if (fd < 0) return 0; x_close(fd); return 1; }
static int isdir(const char *p) { sl fd = x_open(p, O_RDONLY | O_DIRECTORY | O_CLOEXEC, 0); if (fd < 0) return 0; x_close(fd); return 1; }

static void publish_state(void);
static int run_env(int fd, char *const argv[], char *const extra[], int finish);

static int op_mods(int fd)
{
    static char buf[8192];
    sl d = x_open(ROOTDIR "/mods", O_RDONLY | O_DIRECTORY | O_CLOEXEC, 0), n;
    if (d < 0) { say(fd, ""); return 0; }
    while ((n = x_getdents64(d, buf, sizeof buf)) > 0) {
        sl off = 0;
        while (off < n) {
            /* linux_dirent64: u64 ino, s64 off, u16 reclen, u8 type, char name[] */
            unsigned short rec = (unsigned short)((u8)buf[off + 16] | ((u8)buf[off + 17] << 8));
            char *name = buf + off + 19;
            if (name[0] != '.') {
                char p[256], q[256];
                line_t l;
                path3(p, sizeof p, ROOTDIR "/mods/", name, "");
                path3(q, sizeof q, ROOTDIR "/mods/", name, "/.disabled");
                if (isdir(p)) {
                    l.n = 0; l.b[0] = 0;
                    lput(&l, name); lput(&l, exists(q) ? "\tdisabled\n" : "\tenabled\n");
                    say(fd, l.b);
                }
            }
            off += rec;
        }
    }
    x_close(d);
    return 0;
}

static int op_toggle(int fd, const char *id, int enable)
{
    char p[256], q[256];
    if (!valid_id(id)) { say(fd, "bad mod id\n"); return 2; }
    path3(p, sizeof p, ROOTDIR "/mods/", id, "");
    if (!isdir(p)) { say(fd, "no such mod\n"); return 1; }
    path3(q, sizeof q, ROOTDIR "/mods/", id, "/.disabled");
    if (enable) {
        sl r = x_unlink(q);
        if (r < 0 && r != -ENOENT) { say(fd, "can't enable\n"); return 1; }
    } else {
        sl f = x_open(q, O_WRONLY | O_CREAT | O_CLOEXEC, 0600);
        if (f < 0) { say(fd, "can't disable\n"); return 1; }
        x_close(f);
    }
    publish_state();
    say(fd, enable ? "enabled (apply to change files; live mods change now, others at the next start)\n"
                   : "disabled (apply to change files; its hooks stop now)\n");
    return 0;
}

/* mod-file <id> mod.json|settings.json: read-only, for the app (/data/hmgapi is root-only) */
static int op_mod_file(int fd, const char *id, const char *name)
{
    static char buf[MAX_ARG];
    char p[256];
    sl f, n;
    if (!valid_id(id)) { say(fd, "bad mod id\n"); return 2; }
    if (!seq(name, "mod.json") && !seq(name, "settings.json")) { say(fd, "only mod.json or settings.json\n"); return 2; }
    path3(p, sizeof p, ROOTDIR "/mods/", id, "/");
    {
        ul k = slen(p), j = 0;
        while (name[j] && k < sizeof p - 1) p[k++] = name[j++];
        p[k] = 0;
    }
    f = x_open(p, O_RDONLY | O_CLOEXEC, 0);
    if (f < 0) { say(fd, ""); return 1; }
    while ((n = x_read(f, buf, sizeof buf)) > 0) if (frame(fd, 'O', buf, (u32)n)) break;
    x_close(f);
    return 0;
}

/* Does the mod have per-profile settings (state/profile-mods.txt, one id per line, the engine's)? */
static int profile_mod(const char *id)
{
    static char list[8192];
    char *p;
    ul n = slen(id);
    if (read_small(ROOTDIR "/state/profile-mods.txt", list, sizeof list) <= 0) return 0;
    for (p = list; *p; ) {
        char *e = p;
        while (*e && *e != '\n') e++;
        if ((ul)(e - p) == n) {
            ul i = 0;
            while (i < n && p[i] == id[i]) i++;
            if (i == n) return 1;
        }
        p = *e ? e + 1 : e;
    }
    return 0;
}

static int op_setting_get(int fd, const char *id)
{
    static char buf[MAX_ARG];
    char p[256];
    sl f, n;
    if (!valid_id(id) && !seq(id, "hmgapi")) { say(fd, "bad id\n"); return 2; }
    path3(p, sizeof p, ROOTDIR "/settings/", id, ".json");
    if (profile_mod(id)) {   /* the engine's values for the current driver profile (hmgapi.engine.Profiles) */
        char r[256];
        path3(r, sizeof r, ROOTDIR "/state/settings/", id, ".json");
        if (exists(r)) mcpy(p, r, slen(r) + 1);
    }
    f = x_open(p, O_RDONLY | O_CLOEXEC, 0);
    if (f < 0) { say(fd, "{}"); return 0; }
    n = x_read(f, buf, sizeof buf);
    x_close(f);
    if (n > 0) frame(fd, 'O', buf, (u32)n);
    return 0;
}

/* settings/.<id>.<pid><end>: each call its own file (every connection is its own worker, so the
   pid is this call's), so two saves at once don't write into each other's (AwsomeFox, #591) */
static void setting_tmp(line_t *l, const char *id, const char *end)
{
    l->n = 0; l->b[0] = 0;
    lput(l, ROOTDIR "/settings/."); lput(l, id); lput(l, "."); lnum(l, x_getpid()); lput(l, end);
}

/* setting-set's optional profile: the one the values were read for (hmgapid profile's answer) */
static int profile_arg(const char *s)
{
    return seq(s, "-2") || seq(s, "-1") || seq(s, "0") || seq(s, "1") || seq(s, "2");
}

/* prof: null, or the driver profile the caller read the values for; a mod with per-profile
   settings refuses the save (3) once the car is on another (the engine checks, under its lock) */
static int op_setting_set(int fd, const char *id, const char *json, const char *prof)
{
    char p[256];
    line_t t;
    ul n = slen(json);
    sl f;
    int rc;
    if (!valid_id(id) && !seq(id, "hmgapi")) { say(fd, "bad id\n"); return 2; }
    if (prof && !profile_arg(prof)) { say(fd, "bad profile (-2 to 2)\n"); return 2; }
    while (n && (json[n - 1] == '\n' || json[n - 1] == ' ')) n--;
    if (n < 2 || json[0] != '{' || json[n - 1] != '}') { say(fd, "settings must be a JSON object\n"); return 2; }
    x_mkdir(ROOTDIR "/settings", 0700);
    if (profile_mod(id)) {   /* the engine splits them: global, and the current driver profile's */
        static char *extra[] = { "CLASSPATH=" ENGINE_JAR, "ANDROID_ROOT=/system", "ANDROID_DATA=/data", 0 };
        char *a[] = { APP_PROCESS, "/system/bin", "hmgapi.engine.Engine", "settings-store", (char *)id, t.b, (char *)prof, 0 };
        setting_tmp(&t, id, ".json.in");
        f = x_open(t.b, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
        if (f < 0) { say(fd, "can't write settings\n"); return 1; }
        if (wall((int)f, json, n) || x_fsync(f) < 0) { x_close(f); x_unlink(t.b); say(fd, "can't write settings\n"); return 1; }
        x_close(f);
        /* the engine deletes it once read; busy or failed, it's still here: no pile of them */
        rc = run_env(fd, a, extra, 1);
        x_unlink(t.b);
        return rc;
    }
    path3(p, sizeof p, ROOTDIR "/settings/", id, ".json");
    setting_tmp(&t, id, ".json.tmp");
    f = x_open(t.b, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
    if (f < 0) { say(fd, "can't write settings\n"); return 1; }
    if (wall((int)f, json, n) || x_fsync(f) < 0) { x_close(f); x_unlink(t.b); say(fd, "can't write settings\n"); return 1; }
    x_close(f);
    if (x_rename(t.b, p) < 0) { x_unlink(t.b); say(fd, "can't save settings\n"); return 1; }
    publish_state();
    say(fd, "saved (live settings change now; apply for file changes)\n");
    return 0;
}

/* The daemon's own environment (from init: BOOTCLASSPATH, ANDROID_ROOT, ...),
   which Dalvik needs to run the engine; set in main. */
static char **g_env;

/* Runs argv with stdout+stderr streamed to the client as frames. The child gets
   the daemon's environment (minus any LD_PRELOAD), a fixed PATH and
   LD_LIBRARY_PATH, plus `extra` (NULL-terminated, may be 0). With run_limit (seconds) set,
   the command is ended by SIGALRM after that long: the timer stays over the exec, and what
   the command starts doesn't get it. (alarm(2) is OABI only, as time(2).) */
static int run_limit;
static int run_env(int fd, char *const argv[], char *const extra[], int finish)
{
    int pfd[2];
    static char *envp[96];
    int ne = 0, i;
    envp[ne++] = "PATH=/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin";
    envp[ne++] = "LD_LIBRARY_PATH=/vendor/lib:/system/lib";
    for (i = 0; extra && extra[i] && ne < 90; i++) envp[ne++] = extra[i];
    for (i = 0; g_env && g_env[i] && ne < 94; i++) {
        if (spre(g_env[i], "PATH=") || spre(g_env[i], "LD_LIBRARY_PATH=") || spre(g_env[i], "LD_PRELOAD=")) continue;
        envp[ne++] = g_env[i];
    }
    envp[ne] = 0;
    sl pid, n;
    int st = 0, exited = 0;
    char buf[4096];
    if (x_pipe(pfd) < 0) { say(fd, "pipe failed\n"); return 1; }
    pid = x_fork();
    if (pid < 0) { x_close(pfd[0]); x_close(pfd[1]); say(fd, "fork failed\n"); return 1; }
    if (pid == 0) {
        sl nul = x_open("/dev/null", O_RDONLY, 0);
        if (nul >= 0) x_dup2(nul, 0);
        x_dup2(pfd[1], 1);
        x_dup2(pfd[1], 2);
        /* only 0-2 go to the command: the pipe's own fd, the client's socket and the
         * services' pipes stay here */
        for (i = 3; i < 1024; i++) x_close(i);
        if (run_limit) {
            struct { sl every, every_us, sec, usec; } t = { 0, 0, run_limit, 0 };
            x_setitimer(0 /* ITIMER_REAL */, &t, 0);
        }
        x_execve(argv[0], argv, envp);
        x_exit(127);
    }
    x_close(pfd[1]);
    /* Done when the command exits, not when the pipe closes: a background job it started
     * can still hold the pipe. The unit's shell (mksh) keeps copies of fds 1 and 2 above
     * 9 while it applies a job's ">file 2>&1", and the job inherits them, so the boot
     * hook's "(sleep 120; ...) >log 2>&1 &" held hmgapid sh, and the boot script with it
     * (NEMESIS two minutes late, 1.0.0 and 1.0.1). What's left in the pipe once the command
     * has exited is still sent. */
    for (;;) {
        struct { int fd; short ev, rev; } p = { (int)pfd[0], POLLIN, 0 };
        sl pr;
        if (!exited && x_wait4(pid, &st, WNOHANG) == pid) exited = 1;
        pr = x_poll(&p, 1, exited ? 0 : 200);
        if (pr == -EINTR) continue;
        if (pr <= 0) { if (exited) break; continue; }
        n = x_read(pfd[0], buf, sizeof buf);
        if (n == -EINTR) continue;
        if (n <= 0) break;
        if (fd < 0) continue;   /* client gone, finishing: drop the output */
        if (frame(fd, 'O', buf, (u32)n)) {   /* client gone */
            if (!finish) { x_kill(pid, SIGKILL); break; }
            fd = -1;   /* an engine apply must not stop halfway because adb dropped */
        }
    }
    x_close(pfd[0]);
    if (!exited) while (x_wait4(pid, &st, 0) == -EINTR) ;
    if ((st & 0x7f) == 0) return (st >> 8) & 0xff;
    return 128 + (st & 0x7f);
}

static int run(int fd, char *const argv[]) { return run_env(fd, argv, 0, 0); }

/* engine publish-state in the background (state.json + STATE_CHANGED broadcast for running
 * apps): the op that changed something returns at once. One runs at a time, whatever asks:
 * each is a Dalvik VM of 35 MB, and 15 were seen waiting behind each other on a car.
 *   state/publish.want    asked for, not started: any number of changes, one publish
 *   state/publish.doing   started; still there when it failed or was cut off: published again
 *   state/publish.lock    held by the process that runs them (pub_run)
 * A change made while one runs is published after it: its .want comes before its look at the
 * lock, and the process holding the lock looks for .want once more after letting go. Each new
 * request has PUB_TRIES tries of its own; after them the daemon has it tried once more at its
 * next look (svc_tick), then after PUB_RETRY, twice that, and so on up to PUB_RETRY_MAX: what
 * fails for good (settings/hmgapi.json broken) mustn't start an engine every few minutes. */
#define PUB_WANT ROOTDIR "/state/publish.want"
#define PUB_DOING ROOTDIR "/state/publish.doing"
#define PUB_TRIES 3
#ifndef PUB_RETRY
#define PUB_RETRY 300
#endif
#define PUB_RETRY_MAX (12 * PUB_RETRY)
/* An engine that hangs before it has state/engine.lock would keep every later publish waiting for
 * good. One that works waits 15 minutes for that lock at most, 2 for an undo, and then takes
 * seconds: past this it's ended, which counts as a try that failed. */
#ifndef PUB_LIMIT
#define PUB_LIMIT 1800
#endif

/* when what's left to publish was asked for (.doing keeps .want's time), to the nanosecond: a new
 * request in the second of one that failed is another one. 0 when nothing is */
static unsigned long long pub_left(void)
{
    u32 st[32];
    if (x_stat64(PUB_WANT, st) != 0 && x_stat64(PUB_DOING, st) != 0) return 0;
    return ((unsigned long long)st[20] << 32 | st[21]) + 1;   /* st_mtime at 80, its nanoseconds at 84 */
}

/* asked: 0 when .want couldn't be written (/data full): published all the same, as nothing says so later */
static void pub_run(int asked)
{
    static char *a[] = { APP_PROCESS, "/system/bin", "hmgapi.engine.Engine", "publish-state", 0 };
    static char *extra[] = { "CLASSPATH=" ENGINE_JAR, "ANDROID_ROOT=/system", "ANDROID_DATA=/data", 0 };
    struct { sl sec, nsec; } pause = { 2, 0 };
    sl fd = x_open(ROOTDIR "/state/publish.lock", O_RDWR | O_CREAT | O_CLOEXEC, 0600);
    int fails = PUB_TRIES - 1, rc;   /* one left over, nothing new: a single try */
    sl none;
    run_limit = PUB_LIMIT;
    if (!asked || fd < 0) { run_env(-1, a, extra, 1); return; }
    do {
        if (x_flock(fd, 2 | 4 /* LOCK_EX | LOCK_NB */) < 0) return;   /* the one running does it */
        for (;;) {
            none = x_rename(PUB_WANT, PUB_DOING);
            if (none == 0) fails = 0;   /* a new request, also when the one before it just failed for good */
            else if (fails >= PUB_TRIES || !exists(PUB_DOING)) break;
            rc = run_env(-1, a, extra, 1);
            if (rc == 0) { x_unlink(PUB_DOING); fails = PUB_TRIES; continue; }
            if (++fails < PUB_TRIES) x_nanosleep(&pause, 0);
            else logline("the mods' state wasn't published, tried again later: engine publish-state exit", 0, rc, 0);
        }
        x_flock(fd, 8 /* LOCK_UN */);
    } while (none == -ENOENT && exists(PUB_WANT));   /* (not when it's there but can't be taken) */
}

static void pub_start(int asked)
{
    int i;
    sl pid = x_fork();
    if (pid != 0) {   /* parent: reap the middle child; the grandchild is init's */
        if (pid > 0) while (x_wait4(pid, 0, 0) == -EINTR) ;
        return;
    }
    if (x_fork() != 0) x_exit(0);
    x_setsid();
    for (i = 3; i < 1024; i++) x_close(i);   /* the client's socket: it may run for a while */
    pub_run(asked);
    x_exit(0);
}

static void publish_state(void)
{
    sl f;
    x_mkdir(ROOTDIR "/state", 0700);
    f = x_open(PUB_WANT, O_WRONLY | O_CREAT | O_CLOEXEC, 0600);
    if (f >= 0) x_close(f);
    pub_start(f >= 0);
}

/* The engine commands hmgapid passes on, one per line: the command, then its arguments as
   the usage shows them; "-" first: passed on but not in the usage. A new command is a line
   of its own, so two changes adding one don't touch the same line. */
static const char *const ENGINE_OPS[] = {
    "plan",
    "apply [--trial] [--force] [--gear-unknown-ok]",
    "keep",
    "restore",
    "status",
    "recover",
    "install <zip>",
    "remove <id>",
    "safe [on | off]",
    "nemesis-sync",
    "map",
    "map-car [--local | --write | --forget]",
    "verify-map",
    "report [--usb]",
    "rescue-stick",
    "problem record [--no-log] [--crash-dumps] [--crash-reports] [--kernel] [--usb] [--seconds N]",
    "problem stop",
    "boot-guard [reset]",
    "usb-port [reset]",
    "sites",
    "catalog [--refresh]",
    "catalog-plan <id>... [--update]",
    "catalog-install <id>... [--any-car[=<id>,...]] [--any-author=<id>,...]",
    "updates [--refresh]",
    "update <id>... | --all | hmgapi [--force]",
    "update-check",
    "update-source <id> catalogue | releases | off | default",
    "audio-effects [on | off]",
    "-report-options",
    "-usb-scan",
    "-update-hmgapi",
    "-uninstall-hmgapi",
    "-apps",
    "-probe",
    "-release-held",
    0
};

/* sub is the first word of an ENGINE_OPS line */
static int engine_op(const char *sub)
{
    int i;
    for (i = 0; ENGINE_OPS[i]; i++) {
        const char *o = ENGINE_OPS[i], *p = sub;
        if (*o == '-') o++;
        while (*p && *p == *o) p++, o++;
        if (!*p && (!*o || *o == ' ')) return 1;
    }
    return 0;
}

static void engine_usage(int fd)
{
    static char u[1024];
    sl n = 0, i;
    const char *o;
    for (o = "usage: engine "; *o; o++) u[n++] = *o;
    for (i = 0; ENGINE_OPS[i]; i++) {
        if (ENGINE_OPS[i][0] == '-') continue;
        if (n > 14) { u[n++] = ' '; u[n++] = '|'; u[n++] = ' '; }
        for (o = ENGINE_OPS[i]; *o && n < (sl)sizeof u - 2; o++) u[n++] = *o;
    }
    u[n++] = '\n';
    u[n] = 0;
    say(fd, u);
}

/* The patch engine (Java): app_process /system/bin hmgapi.engine.Engine <args> */
static int op_engine(int fd, int argc, char **argv)
{
    char *a[MAX_ARGS + 4];
    static char *extra[] = { "CLASSPATH=" ENGINE_JAR, "ANDROID_ROOT=/system", "ANDROID_DATA=/data", 0 };
    int i, n = 0;
    const char *sub = argc > 1 ? argv[1] : "";
    if (!engine_op(sub)) {
        engine_usage(fd);
        return 2;
    }
    a[n++] = APP_PROCESS;
    a[n++] = "/system/bin";
    a[n++] = "hmgapi.engine.Engine";
    for (i = 1; i < argc && n < MAX_ARGS + 3; i++) a[n++] = argv[i];
    a[n] = 0;
    return run_env(fd, a, extra, 1);
}

/* One setting by key, HMG-API's own (id hmgapi) or a mod's (hmgapi.engine.SettingCommand,
   docs/settings.md): setting list [<id>] [--json] | get <id> <key> | set <id> <key> <value> |
   reset <id> <key>. mod: a mod's own app, which may only name its own mod (list: its own). */
static int op_setting(int fd, int argc, char **argv, const char *mod)
{
    static char *extra[] = { "CLASSPATH=" ENGINE_JAR, "ANDROID_ROOT=/system", "ANDROID_DATA=/data", 0 };
    char *a[10];
    int i, n = 0;
    const char *v = argc > 1 ? argv[1] : "";
    int list = seq(v, "list"), json = argc > 2 && seq(argv[argc - 1], "--json");
    int args = argc - json;   /* without --json */
    if (list ? args > 3 : !((seq(v, "get") || seq(v, "reset")) && argc == 4) && !(seq(v, "set") && argc == 5)) {
        say(fd, "usage: setting list [<id>] [--json] | get <id> <key> | set <id> <key> <value> | reset <id> <key>\n");
        return 2;
    }
    if (mod && !(list && args == 2) && !seq(argv[2], mod)) { say(fd, "a mod's app may only use its own mod's settings\n"); return 13; }
    a[n++] = APP_PROCESS;
    a[n++] = "/system/bin";
    a[n++] = "hmgapi.engine.Engine";
    a[n++] = "setting";
    a[n++] = argv[1];
    if (mod && list && args == 2) a[n++] = (char *)mod;   /* a mod's app: list means its own */
    for (i = 2; i < argc; i++) a[n++] = argv[i];
    a[n] = 0;
    return run_env(fd, a, extra, 1);
}

/* The car's driver profile as HMG-API last heard it (state/profile, the engine's):
   0 Guest, 1 Profile 1, 2 Profile 2, -1 not known yet, -2 the car has no driver profiles
   (it said none since it started: one for everyone). */
static int op_profile(int fd)
{
    char b[8];
    b[0] = 0;   /* read_small leaves it as it was when the file can't be opened */
    if (read_small(ROOTDIR "/state/profile", b, sizeof b) > 0 && (b[0] == '0' || b[0] == '1' || b[0] == '2')) {
        b[1] = '\n'; b[2] = 0;
        say(fd, b);
    } else if (b[0] == 'n') {
        say(fd, "-2\n");
    } else {
        say(fd, "-1\n");
    }
    return 0;
}

/* What the car just did (HMG-API's watcher in system_server): switched to profile 0-2, logged
   Guest off (Guest back to defaults), or copied Guest to Profile 1. The engine moves the mods'
   per-profile settings to match and tells the running apps (hmgapi.engine.Profiles). */
static int op_profile_event(int fd, const char *what)
{
    static char *extra[] = { "CLASSPATH=" ENGINE_JAR, "ANDROID_ROOT=/system", "ANDROID_DATA=/data", 0 };
    char *a[] = { APP_PROCESS, "/system/bin", "hmgapi.engine.Engine", "profile", (char *)what, 0 };
    if (!seq(what, "0") && !seq(what, "1") && !seq(what, "2") && !seq(what, "none") && !seq(what, "guest-off") && !seq(what, "guest-to-1")) {
        say(fd, "usage: profile-event 0|1|2|none|guest-off|guest-to-1\n");
        return 2;
    }
    return run_env(fd, a, extra, 1);
}

/* /system remount, keeping the mount's nosuid/nodev/noexec flags (clearing
   MS_NOSUID on these locked mounts makes the kernel refuse the remount). */
static int op_remount(int fd, const char *mode)
{
    static char buf[16384];
    int rw = seq(mode, "rw");
    sl f, n, i = 0;
    int ok = 0;
    if (!rw && !seq(mode, "ro")) { say(fd, "usage: remount rw|ro\n"); return 2; }
    f = x_open("/proc/mounts", O_RDONLY | O_CLOEXEC, 0);
    if (f < 0) { say(fd, "no /proc/mounts\n"); return 1; }
    n = x_read(f, buf, sizeof buf - 1);
    x_close(f);
    if (n <= 0) return 1;
    buf[n] = 0;
    while (i < n) {
        char *fld[4]; int k = 0; sl e = i;
        while (e < n && buf[e] != '\n') e++;
        buf[e] = 0;
        {
            char *p = buf + i;
            while (k < 4 && *p) {
                fld[k++] = p;
                while (*p && *p != ' ') p++;
                if (*p) *p++ = 0;
            }
        }
        if (k == 4 && seq(fld[1], "/system")) {
            ul fl = MS_REMOUNT | (rw ? 0 : MS_RDONLY);
            int ro = 0;
            sl d, r;
            if (sstr(fld[3], "nosuid")) fl |= MS_NOSUID;
            if (sstr(fld[3], "nodev")) fl |= MS_NODEV;
            if (sstr(fld[3], "noexec")) fl |= MS_NOEXEC;
            if (rw && spre(fld[0], "/dev/")) {
                d = x_open(fld[0], O_RDONLY | O_CLOEXEC, 0);
                if (d >= 0) { x_ioctl(d, BLKROSET, &ro); x_close(d); }
            }
            r = x_mount(fld[0], "/system", fld[2], fl, 0);
            if (r == 0) ok = 1;
            else {
                line_t l; l.n = 0; l.b[0] = 0;
                lput(&l, "remount failed, errno "); lnum(&l, -r); lput(&l, r == -16 ? " (busy: a file is open for writing)\n" : "\n");
                say(fd, l.b);
            }
        }
        i = e + 1;
    }
    if (ok) say(fd, rw ? "/system is rw\n" : "/system is ro\n");
    return ok ? 0 : 1;
}

/* ---- binds: a mod's binary bind-mounted over a stock one (e.g. our adbd over
 * /sbin/adbd on the read-only rootfs), its init service restarted, and checked:
 * the service must come up running our file and stay up, or the mount is
 * dropped and the stock service restarted. Nothing on disk changes; a restart
 * of the head unit always brings the stock binary back.
 *   ROOTDIR/state/binds.txt     wanted, "src target service" per line (the engine writes it)
 *   ROOTDIR/state/binds.active  what's mounted now
 *   ROOTDIR/state/binds.failed  lines that failed their check: not tried again
 *                               until the engine writes binds.txt anew
 *   ROOTDIR/state/binds.trying  a line once for each try in a row that never got to its check's
 *                               end: on disk before the mount, out after it. A bind that hangs
 *                               or restarts the unit leaves it there, and after BIND_TRIES it
 *                               counts as failed. Not after one: a power cut in those few
 *                               seconds leaves it too
 * Safe mode (SAFEFILE): none but /sbin/adbd's, the way to mend a unit with no screen; one
 * that's mounted already stays until the restart. A skipped one keeps its lines in binds.trying. */
#define BIND_TRIES 2

static void sleep_ms(long ms)
{
    long ts[2];
    ts[0] = ms / 1000; ts[1] = (ms % 1000) * 1000000L;
    x_nanosleep(ts, 0);
}

/* dev and inode of a path (stat64 on ARM EABI: st_dev at 0, st_ino at 96) */
static int file_id(const char *p, unsigned long long id[2])
{
    unsigned long long st[16];
    if (x_stat64(p, st) < 0) return -1;
    id[0] = st[0];
    id[1] = st[12];
    return 0;
}

static int read_small(const char *p, char *buf, ul cap)
{
    sl f = x_open(p, O_RDONLY | O_CLOEXEC, 0), n, t = 0;
    if (f < 0) return -1;
    while (t < (sl)cap - 1 && (n = x_read(f, buf + t, cap - 1 - t)) > 0) t += n;
    x_close(f);
    buf[t < 0 ? 0 : t] = 0;
    return (int)t;
}

static int write_mode(const char *p, const char *s, int mode)
{
    char t[256];
    sl f;
    path3(t, sizeof t, p, ".tmp", "");
    f = x_open(t, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, mode);
    if (f < 0) return -1;
    x_chmod(t, mode);
    if (wall((int)f, s, slen(s)) || x_fsync(f) < 0) { x_close(f); x_unlink(t); return -1; }
    x_close(f);
    return x_rename(t, p) < 0 ? -1 : 0;
}

static int write_small(const char *p, const char *s)
{
    return write_mode(p, s, 0600);
}

/* pid whose argv[0] is target and whose executable is src (by dev+inode), or 0 */
static sl service_pid(const char *target, unsigned long long src[2])
{
    static char buf[4096];
    sl d = x_open("/proc", O_RDONLY | O_DIRECTORY | O_CLOEXEC, 0), n, found = 0;
    if (d < 0) return 0;
    while (!found && (n = x_getdents64(d, buf, sizeof buf)) > 0) {
        sl off = 0;
        while (off < n && !found) {
            unsigned short rec = (unsigned short)((u8)buf[off + 16] | ((u8)buf[off + 17] << 8));
            char *name = buf + off + 19, p[64], cmd[256];
            unsigned long long id[2];
            if (name[0] >= '1' && name[0] <= '9') {
                path3(p, sizeof p, "/proc/", name, "/cmdline");
                if (read_small(p, cmd, sizeof cmd) > 0 && seq(cmd, target)) {
                    path3(p, sizeof p, "/proc/", name, "/exe");
                    if (file_id(p, id) == 0 && id[0] == src[0] && id[1] == src[1]) {
                        sl v = 0; char *c = name;
                        while (*c >= '0' && *c <= '9') v = v * 10 + (*c++ - '0');
                        found = v;
                    }
                }
            }
            off += rec;
        }
    }
    x_close(d);
    return found;
}

/* fd -1: setprop's output is dropped, and it's never killed if the client goes
 * away (a stop without its start would leave the service down) */
static void svc_restart(const char *service)
{
    char *stop[] = { "/system/bin/setprop", "ctl.stop", (char *)service, 0 };
    char *start[] = { "/system/bin/setprop", "ctl.start", (char *)service, 0 };
    run(-1, stop);
    sleep_ms(1000);
    run(-1, start);
}

static int is_mounted(const char *target)
{
    static char buf[16384];
    char pat[260];
    if (read_small("/proc/mounts", buf, sizeof buf) < 0) return 0;
    path3(pat, sizeof pat, " ", target, " ");
    return sstr(buf, pat) != 0;
}

static int valid_bind(const char *src, const char *target, const char *service)
{
    const char *c;
    if (!spre(src, ROOTDIR "/mods/") || sstr(src, "..")) return 0;   /* a file in a mod's own folder */
    if (!(spre(target, "/sbin/") || spre(target, "/system/bin/")) || sstr(target, "..")) return 0;
    if (!*service) return 0;
    for (c = service; *c; c++) if (!((*c >= 'a' && *c <= 'z') || (*c >= '0' && *c <= '9') || *c == '_')) return 0;
    return 1;
}

/* one wanted bind: mount, restart, check; 0 = running our binary */
static int bind_one(int fd, const char *src, const char *target, const char *service)
{
    unsigned long long sid[2], tid[2];
    int tries;
    line_t l;
    if (!valid_bind(src, target, service)) { say(fd, "bind refused (paths or service name)\n"); return 2; }
    if (file_id(src, sid) < 0) { say(fd, "bind: no "); say(fd, src); say(fd, "\n"); return 1; }
    if (file_id(target, tid) < 0) { say(fd, "bind: no "); say(fd, target); say(fd, "\n"); return 1; }
    if (!(tid[0] == sid[0] && tid[1] == sid[1])) {
        if (x_mount(src, target, 0, MS_BIND, 0) < 0) { say(fd, "bind: mount failed\n"); return 1; }
    }
    svc_restart(service);
    for (tries = 0; tries < 12; tries++) {
        sl pid;
        sleep_ms(1000);
        pid = service_pid(target, sid);
        if (pid > 0) {
            int alive = 1, k;
            for (k = 0; k < 3; k++) {
                sleep_ms(1000);
                if (service_pid(target, sid) != pid) { alive = 0; break; }
            }
            if (alive) {
                l.n = 0; l.b[0] = 0;
                lput(&l, "bind: "); lput(&l, service); lput(&l, " runs "); lput(&l, src); lput(&l, "\n");
                say(fd, l.b);
                return 0;
            }
        }
    }
    /* didn't come up as ours: stock back */
    x_umount2(target, MNT_DETACH);
    svc_restart(service);
    l.n = 0; l.b[0] = 0;
    lput(&l, "bind: "); lput(&l, service); lput(&l, " didn't stay up with "); lput(&l, src);
    lput(&l, "; stock "); lput(&l, target); lput(&l, " restarted\n");
    say(fd, l.b);
    logline("bind failed, stock restored", 0, 0, 0);
    return 1;
}

/* append "line\n" to a NUL-terminated buffer, if it fits */
static void apnd(char *buf, ul cap, const char *line)
{
    ul n = slen(buf), m = slen(line);
    if (n + m + 2 > cap) return;
    mcpy(buf + n, line, m);
    buf[n + m] = '\n';
    buf[n + m + 1] = 0;
}

/* how many of text's lines are this one */
static int count_line(const char *text, const char *line)
{
    ul n = slen(line);
    const char *p = text;
    int c = 0;
    while (*p) {
        const char *e = p;
        while (*e && *e != '\n') e++;
        if ((ul)(e - p) == n) {
            ul i = 0;
            while (i < n && p[i] == line[i]) i++;
            if (i == n) c++;
        }
        p = *e ? e + 1 : e;
    }
    return c;
}

static int has_line(const char *text, const char *line) { return count_line(text, line) > 0; }

/* text without its lines that are this one */
static void drop_line(char *text, const char *line)
{
    ul n = slen(line);
    char *o = text;
    const char *p = text;
    while (*p) {
        const char *e = p;
        ul i = 0;
        while (*e && *e != '\n') e++;
        while (i < n && p + i < e && p[i] == line[i]) i++;
        if (i == n && p + n == e) p = *e ? e + 1 : e;
        else {
            if (*e) e++;
            while (p < e) *o++ = *p++;
        }
    }
    *o = 0;
}

/* the bind on "src target service" (line) with binds.trying around it; trying: that file's text */
static int bind_try(int fd, char *trying, ul cap, const char *line, char **f)
{
    sl d;
    int rc;
    apnd(trying, cap, line);
    write_small(ROOTDIR "/state/binds.trying", trying);
    d = x_open(ROOTDIR "/state", O_RDONLY | O_DIRECTORY | O_CLOEXEC, 0);   /* its rename too, before a hang */
    if (d >= 0) { x_fsync(d); x_close(d); }
    rc = bind_one(fd, f[0], f[1], f[2]);
    drop_line(trying, line);   /* it came to its end: its cut-off tries before don't count any more */
    return rc;
}

static int op_binds(int fd)
{
    static char want[4096], active[4096], failed[4096], next[4096], nfail[4096], tried[4096], trying[4096], kept[4096], line[512];
    char *p;
    int rc = 0;
    if (read_small(ROOTDIR "/state/binds.txt", want, sizeof want) < 0) want[0] = 0;
    if (read_small(ROOTDIR "/state/binds.active", active, sizeof active) < 0) active[0] = 0;
    if (read_small(ROOTDIR "/state/binds.failed", failed, sizeof failed) < 0) failed[0] = 0;
    if (read_small(ROOTDIR "/state/binds.trying", tried, sizeof tried) < 0) tried[0] = 0;
    next[0] = 0; nfail[0] = 0; trying[0] = 0; kept[0] = 0;
    /* the cut-off tries of the lines still wanted */
    for (p = tried; *p; ) {
        char *e = p; ul n;
        while (*e && *e != '\n') e++;
        n = (ul)(e - p);
        if (n && n < sizeof line) {
            mcpy(line, p, n); line[n] = 0;
            if (has_line(want, line)) apnd(trying, sizeof trying, line);
        }
        p = *e ? e + 1 : e;
    }
    /* no longer wanted: unmount, stock service back */
    for (p = active; *p; ) {
        char *e = p, *f[3]; int k = 0; ul n;
        while (*e && *e != '\n') e++;
        n = (ul)(e - p);
        if (n && n < sizeof line) {
            mcpy(line, p, n); line[n] = 0;
            if (!has_line(want, line)) {
                char *q = line;
                while (k < 3 && *q) { f[k++] = q; while (*q && *q != ' ') q++; if (*q) *q++ = 0; }
                if (k == 3 && is_mounted(f[1])) {
                    x_umount2(f[1], MNT_DETACH);
                    svc_restart(f[2]);
                    say(fd, "unbind: "); say(fd, f[1]); say(fd, " stock again\n");
                }
            }
        }
        p = *e ? e + 1 : e;
    }
    /* wanted: bind (again after a restart), unless it failed before */
    for (p = want; *p; ) {
        char *e = p, *f[3]; int k = 0; ul n;
        while (*e && *e != '\n') e++;
        n = (ul)(e - p);
        if (n && n < sizeof line) {
            mcpy(line, p, n); line[n] = 0;
            unsigned long long a[2], b[2];
            char copy0[512], *g[3], *q0;
            int k0 = 0;
            mcpy(copy0, line, n + 1);
            q0 = copy0;
            while (k0 < 3 && *q0) { g[k0++] = q0; while (*q0 && *q0 != ' ') q0++; if (*q0) *q0++ = 0; }
            if (k0 == 3 && has_line(active, line) && file_id(g[0], a) == 0 && file_id(g[1], b) == 0
                && a[0] == b[0] && a[1] == b[1]) {
                apnd(next, sizeof next, line);   /* still mounted (QuickBoot resume): leave it running */
            } else if (has_line(failed, line)) {
                say(fd, "skip (failed before): "); say(fd, line); say(fd, "\n");
                apnd(nfail, sizeof nfail, line);
            } else if (k0 == 3 && exists(SAFEFILE) && !seq(g[1], "/sbin/adbd")) {
                say(fd, "skip (safe mode): "); say(fd, line); say(fd, "\n");
                for (k = count_line(trying, line); k > 0; k--) apnd(kept, sizeof kept, line);   /* its cut-off tries still count after safe mode */
            } else if (count_line(trying, line) >= BIND_TRIES) {
                say(fd, "bind: given up, the unit went down during its last tries: "); say(fd, line); say(fd, "\n");
                logline("bind given up: the unit went down during its last tries", 0, 0, 0);
                apnd(nfail, sizeof nfail, line);
                apnd(failed, sizeof failed, line);
                write_small(ROOTDIR "/state/binds.failed", failed);   /* now: the next bind may hang too */
                rc = 1;
            } else {
                char copy[512], *q;
                mcpy(copy, line, n + 1);
                q = copy;
                while (k < 3 && *q) { f[k++] = q; while (*q && *q != ' ') q++; if (*q) *q++ = 0; }
                if (k == 3 && bind_try(fd, trying, sizeof trying, line, f) == 0) apnd(next, sizeof next, line);
                else { apnd(nfail, sizeof nfail, line); rc = 1; }
            }
        }
        p = *e ? e + 1 : e;
    }
    write_small(ROOTDIR "/state/binds.active", next);
    write_small(ROOTDIR "/state/binds.failed", nfail);
    if (kept[0]) write_small(ROOTDIR "/state/binds.trying", kept);
    else x_unlink(ROOTDIR "/state/binds.trying");
    if (!want[0] && !active[0]) say(fd, "no binds\n");
    return rc;
}

/* ---- services: mods' background processes, started and watched here, so a
 * mod's daemon needs no NEMESIS service and no boot script of its own.
 *   ROOTDIR/state/services.txt  wanted (the engine writes it for the enabled mods), per line:
 *     <mod> <name> <user> <start> <restart> <kind> <path> <class|-> [args...]
 *     user root | system | app:<package>; start boot | android; restart yes | no;
 *     kind jar (app_process with CLASSPATH=<path>, main <class>) | script (sh <path>)
 *   ROOTDIR/state/services.status  what runs now: <mod> <name> <state> <pid> <fails>
 *   ROOTDIR/state/ctl/  requests from ops (workers are forked: they can't touch this
 *     table): "restart|stop|start <mod> <name>"
 *   ROOTDIR/logs/<mod>/<name>.log  its output, through a pipe the daemon reads: LOG_MAX,
 *     then .1, while it runs; more than LOG_RATE in LOG_WINDOW s is left out (one line says so)
 *   ROOTDIR/run/<mod>/<name>/      its own folder (HMGAPI_DATA, ANDROID_DATA for its
 *     dalvik-cache), owned by its user
 *   ROOTDIR/state/service-priority.txt  "<mod> <name> normal": runs at normal priority; every
 *     other mod's service gets nice MOD_NICE and the lowest best-effort I/O class
 * A mod turned off is dropped from services.txt by the engine: stopped here (TERM,
 * then KILL after 5 s, the home Wi-Fi keeper 45 s); turned on: started. A service that keeps exiting within a
 * minute is started again after 1, 2, 4 ... 300 s, and given up after 10 tries.
 * Safe mode (SAFEFILE): only HMG-API's own lines count, so every mod's service stops,
 * boot-start ones included. */
#define MAX_SVC 32
#define SVC_LINE 512
#define SVC_FIELDS 24
enum { S_WAIT, S_RUN, S_EXITED, S_FAILED, S_STOPPED };
static const char *const s_names[] = { "waiting", "running", "exited", "failed", "stopped" };
struct svc {
    char line[SVC_LINE], buf[SVC_LINE];
    char *f[SVC_FIELDS + 1];
    int nf, state, fails, gone, stopping;
    int outfd, logfd;   /* its output pipe (read end) and log, -1 when closed */
    sl pid;
    long next, started, kill_at;
    long logsize, win_start, win_bytes;
    unsigned long long dropped;   /* left out in this window */
};
static struct svc svcs[MAX_SVC];
static int nsvc, android_up, status_dirty, safe_mode;
static long last_android_check;
static char svc_text[16384], apps_synced[8192];
static int apps_sync_pending = 1;

static int svc_name_ok(const char *s)
{
    ul n = slen(s);
    if (n == 0 || n > 32) return 0;
    for (; *s; s++) if (!((*s >= 'a' && *s <= 'z') || (*s >= '0' && *s <= '9') || *s == '-' || *s == '_')) return 0;
    return 1;
}

static void svc_parse(struct svc *v)
{
    char *q = v->buf;
    mcpy(v->buf, v->line, slen(v->line) + 1);
    v->nf = 0;
    while (*q && v->nf < SVC_FIELDS) {
        while (*q == ' ') *q++ = 0;
        if (!*q) break;
        v->f[v->nf++] = q;
        while (*q && *q != ' ') q++;
    }
    v->f[v->nf] = 0;
}

/* run a small command, its output into buf (getprop) */
static int capture(char *const argv[], char *buf, ul cap)
{
    int pfd[2], st = 0;
    sl pid, n, t = 0;
    static char *envp[] = { "PATH=/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin", "LD_LIBRARY_PATH=/vendor/lib:/system/lib", 0 };
    buf[0] = 0;
    if (x_pipe(pfd) < 0) return -1;
    pid = x_fork();
    if (pid < 0) { x_close(pfd[0]); x_close(pfd[1]); return -1; }
    if (pid == 0) {
        int i;
        x_dup2(pfd[1], 1);
        for (i = 3; i < 1024; i++) x_close(i);
        x_execve(argv[0], argv, envp);
        x_exit(127);
    }
    x_close(pfd[1]);
    while (t < (sl)cap - 1 && (n = x_read(pfd[0], buf + t, cap - 1 - t)) != 0) {
        if (n == -EINTR) continue;
        if (n < 0) break;
        t += n;
    }
    buf[t] = 0;
    x_close(pfd[0]);
    while (x_wait4(pid, &st, 0) == -EINTR) ;
    return (int)t;
}

static void svc_log(const char *what, struct svc *v, sl n)
{
    line_t l; l.n = 0; l.b[0] = 0;
    lput(&l, v->f[0]); lput(&l, "/"); lput(&l, v->f[1]);
    logline(what, l.b, n, 0);
}

/* ---- a service's log, written here from its output pipe */
static void svc_logpath(struct svc *v, char *p, ul cap)
{
    path3(p, cap, ROOTDIR "/logs/", v->f[0], "/");
    path3(p, cap, p, v->f[1], ".log");
}

static void svc_log_open(struct svc *v, int fresh)
{
    char p[256], old[260];
    unsigned long long st[16];
    long long big = 0;
    svc_logpath(v, p, sizeof p);
    if (!fresh) {
        /* far past the cap: grown before logs were capped while running (one release's looping
         * service: 885 MB in 8 s). Emptied, not kept as .1, so /data gets the room back now. */
        path3(old, sizeof old, p, ".1", "");
        if (x_stat64(old, st) == 0 && (long long)st[6] > 2LL * LOG_MAX) x_unlink(old);
        if (x_stat64(p, st) == 0 && (long long)st[6] > 2LL * LOG_MAX) { big = (long long)st[6]; fresh = 1; }
    }
    v->logfd = (int)x_open(p, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC | (fresh ? O_TRUNC : 0), 0600);
    v->logsize = 0;
    if (v->logfd >= 0 && !fresh && x_stat64(p, st) == 0) v->logsize = (long)st[6];   /* st_size at 48 */
    if (v->logfd >= 0 && big) {
        line_t l; l.n = 0; l.b[0] = 0;
        lput(&l, "[hmgapid] this log was "); lnum(&l, (sl)(big >> 20)); lput(&l, " MB: emptied\n");
        if (wall(v->logfd, l.b, l.n) == 0) v->logsize = (long)l.n;
    }
}

/* into the log, never past LOG_MAX: a full log becomes .1 (the old .1 goes) */
static void svc_log_put(struct svc *v, const char *b, ul n)
{
    while (n > 0) {
        ul k;
        if (v->logfd < 0) svc_log_open(v, 0);
        if (v->logfd < 0) return;
        if (v->logsize >= LOG_MAX) {
            char p[256], old[260];
            svc_logpath(v, p, sizeof p);
            path3(old, sizeof old, p, ".1", "");
            x_close(v->logfd);
            x_rename(p, old);
            svc_log_open(v, 1);
            continue;
        }
        k = (ul)(LOG_MAX - v->logsize);
        if (k > n) k = n;
        if (wall(v->logfd, b, k)) return;
        v->logsize += (long)k;
        b += k;
        n -= k;
    }
}

/* a new window: say how much the last one left out */
static void svc_log_window(struct svc *v, long now, int force)
{
    if (!force && now - v->win_start < LOG_WINDOW) return;
    if (v->dropped) {
        line_t l; l.n = 0; l.b[0] = 0;
        lput(&l, "[hmgapid] "); lnum(&l, (sl)((v->dropped + 1023) / 1024)); lput(&l, " KB of output left out\n");
        svc_log_put(v, l.b, l.n);
        svc_log("service output left out (KB)", v, (sl)((v->dropped + 1023) / 1024));
    }
    v->win_start = now;
    v->win_bytes = 0;
    v->dropped = 0;
}

static void svc_log_out(struct svc *v, const char *b, ul n, long now)
{
    svc_log_window(v, now, 0);
    if (!v->dropped && v->win_bytes < LOG_RATE) {   /* what fits in this window's budget */
        ul room = (ul)(LOG_RATE - v->win_bytes), k = n < room ? n : room;
        v->win_bytes += (long)k;
        svc_log_put(v, b, k);
        b += k;
        n -= k;
    }
    if (n == 0) return;
    if (!v->dropped) {
        line_t l; l.n = 0; l.b[0] = 0;
        lput(&l, "\n[hmgapid] more than "); lnum(&l, LOG_RATE / 1024); lput(&l, " KB of output in "); lnum(&l, LOG_WINDOW);
        lput(&l, " s: the rest is left out until the next "); lnum(&l, LOG_WINDOW); lput(&l, " s\n");
        svc_log_put(v, l.b, l.n);
    }
    v->dropped += n;
}

static void svc_out_close(struct svc *v, long now)
{
    if (v->outfd >= 0) x_close(v->outfd);
    v->outfd = -1;
    svc_log_window(v, now, 1);
    if (v->logfd >= 0) x_close(v->logfd);
    v->logfd = -1;
}

/* its pipe is readable: what's there into the log; at EOF (it and everything it started
 * have closed it) the pipe and the log are closed */
static void svc_read(struct svc *v, long now)
{
    static char b[65536];
    sl n = x_read(v->outfd, b, sizeof b);
    if (n == -EINTR || n == -11 /* EAGAIN */) return;
    if (n <= 0) { svc_out_close(v, now); return; }
    svc_log_out(v, b, (ul)n, now);
}
/* A folder with this mode and owner. Never through a symlink: a service's own folder
   belongs to its user, who could put a link where its dalvik-cache goes, and chmod/chown
   by path would then hand that user whatever the link points at. Anything there that
   isn't a folder is taken away and the folder made. */
static void mkdir_owned(const char *p, int mode, int uid, int gid)
{
    sl fd;
    x_mkdir(p, mode);
    fd = x_open(p, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC, 0);
    if (fd < 0) {
        x_unlink(p);
        if (x_mkdir(p, mode) < 0) return;
        fd = x_open(p, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC, 0);
        if (fd < 0) return;
    }
    x_fchmod(fd, mode);
    if (uid >= 0) x_fchown(fd, uid, gid);
    x_close(fd);
}

static int ble_enabled(void)
{
    unsigned long long st[16];
    char b[512];
    sl n, i;
    if (x_stat64(ROOTDIR "/settings/allow/ble", st) == 0) return 1;
    n = read_small(ROOTDIR "/public/state.json", b, sizeof b);
    for (i = 0; i + 10 < n; i++) {
        if (b[i] == '"' && b[i + 1] == 'b' && b[i + 2] == 'l' && b[i + 3] == 'e' && b[i + 4] == '"' && b[i + 5] == ':') {
            sl j = i + 6;
            while (j < n && b[j] == ' ') j++;
            return j + 4 <= n && b[j] == 't' && b[j + 1] == 'r' && b[j + 2] == 'u' && b[j + 3] == 'e';
        }
    }
    return 0;
}

static void write_status(void)
{
    /* last_pub: public/services.txt as last written (only while BLE is on, for BleAuth).
       It only changes when a service starts or stops (or the BLE switch flips), so it's
       rewritten (with an fsync) only then, not on every state change. */
    static char st[8192], pub[4096], last_pub[4096];
    static int pub_there;
    int i, ble = ble_enabled();
    st[0] = 0; pub[0] = 0;
    for (i = 0; i < nsvc; i++) {
        line_t l; l.n = 0; l.b[0] = 0;
        if (svcs[i].gone) continue;
        lput(&l, svcs[i].f[0]); lput(&l, " "); lput(&l, svcs[i].f[1]); lput(&l, " ");
        lput(&l, s_names[svcs[i].state]); lput(&l, " "); lnum(&l, svcs[i].pid); lput(&l, " "); lnum(&l, svcs[i].fails);
        apnd(st, sizeof st, l.b);
        if (ble && svcs[i].state == S_RUN && svcs[i].pid > 0 && !seq(svcs[i].f[0], "hmgapi")) {
            l.n = 0; l.b[0] = 0;
            lnum(&l, svcs[i].pid); lput(&l, " "); lput(&l, svcs[i].f[0]);
            apnd(pub, sizeof pub, l.b);
        }
    }
    write_small(ROOTDIR "/state/services.status", st);
    if (!ble) {
        if (pub_there) {
            x_unlink(ROOTDIR "/public/services.txt");
            last_pub[0] = 0;
            pub_there = 0;
        }
    } else if (!pub_there || !seq(pub, last_pub)) {
        mkdir_owned(ROOTDIR "/public", 0755, -1, -1);
        if (write_mode(ROOTDIR "/public/services.txt", pub, 0644) == 0) {
            ul k = 0;
            while (pub[k] && k + 1 < sizeof last_pub) { last_pub[k] = pub[k]; k++; }
            last_pub[k] = 0;
            pub_there = 1;
        }
    }
    status_dirty = 0;
}


/* the user a service runs as: uid, gid, groups; -1 when its app isn't installed */
static int svc_user(const char *user, u32 *gids, int *ng)
{
    static const u32 sys_groups[] = { 1000, 1007, 1015, 1023, 1028, 3001, 3002, 3003 };   /* system, log, sdcard_rw, media_rw, sdcard_r, net_bt_admin, net_bt, inet */
    int i;
    *ng = 0;
    if (seq(user, "root")) return 0;
    if (seq(user, "system")) {
        for (i = 0; i < (int)(sizeof sys_groups / sizeof sys_groups[0]); i++) gids[(*ng)++] = sys_groups[i];
        return 1000;
    }
    if (spre(user, "app:")) return pkg_uid(user + 4, gids, ng);
    return -1;
}

/* a mod's services' group (the engine's state/service-gids.txt, "<mod> <gid>"): MOD_GID (no
 * cellular), HOME_GID (no cellular, home Wi-Fi) or 0 (the owner allowed cellular: its own). Not
 * listed: MOD_GID. HMG-API's own services keep their own. */
static int svc_gid(const char *mod, int uid)
{
    static char b[4096];
    sl n;
    int fd, g;
    char *p;
    ul k = slen(mod);
    if (seq(mod, "hmgapi")) return uid;
    fd = (int)x_open(ROOTDIR "/state/service-gids.txt", O_RDONLY, 0);
    if (fd < 0) return MOD_GID;
    n = x_read(fd, b, sizeof b - 1);
    x_close(fd);
    if (n <= 0) return MOD_GID;
    b[n] = 0;
    for (p = b; *p; ) {
        if (spre(p, mod) && p[k] == ' ') {
            for (g = 0, p += k + 1; *p >= '0' && *p <= '9'; p++) g = g * 10 + (*p - '0');
            return g == MOD_GID || g == HOME_GID ? g : uid;
        }
        while (*p && *p != '\n') p++;
        if (*p) p++;
    }
    return MOD_GID;
}

/* a service's nice value: HMG-API's own 0; a mod's MOD_NICE unless the engine's
 * state/service-priority.txt has "<mod> <name> normal" (its mod.json asked) */
static int svc_nice(const char *mod, const char *name)
{
    static char b[4096];
    char want[96];
    if (seq(mod, "hmgapi")) return 0;
    path3(want, sizeof want, mod, " ", name);
    path3(want, sizeof want, want, " normal", "");
    if (read_small(ROOTDIR "/state/service-priority.txt", b, sizeof b) < 0) return MOD_NICE;
    return has_line(b, want) ? 0 : MOD_NICE;
}

static void svc_start(struct svc *v, long now)
{
    char path[256], dir[256], data[256], cache[256], logp[256], envb[6][300];
    static char *envp[110];
    char *argv[SVC_FIELDS + 6];
    u32 gids[20];
    int ng, uid, gid, ne = 0, na = 0, i, go[2], op[2], nice;
    sl pid, lf;
    const char *mod = v->f[0], *name = v->f[1], *kind = v->f[5], *rel = v->f[6], *cls = v->f[7];
    uid = svc_user(v->f[2], gids, &ng);
    if (uid < 0) {   /* its app isn't installed (yet): try again later */
        if (v->fails == 0) svc_log("service waits for its app", v, -1);
        v->fails = 0;
        v->next = now + 30;
        return;
    }
    if (rel[0] == '/') path3(path, sizeof path, rel, "", "");   /* HMG-API's own (svc_valid) */
    else {
        path3(path, sizeof path, ROOTDIR "/mods/", mod, "/");
        path3(path, sizeof path, path, rel, "");
    }
    path3(dir, sizeof dir, ROOTDIR "/run/", mod, "");
    path3(data, sizeof data, dir, "/", name);
    path3(cache, sizeof cache, data, "/dalvik-cache", "");
    mkdir_owned(ROOTDIR "/run", 0711, -1, -1);
    mkdir_owned(dir, 0711, -1, -1);
    mkdir_owned(data, 0700, uid, uid);
    mkdir_owned(cache, 0700, uid, uid);
    path3(logp, sizeof logp, ROOTDIR "/logs/", mod, "");
    mkdir_owned(ROOTDIR "/logs", 0700, -1, -1);
    mkdir_owned(logp, 0700, -1, -1);
    path3(logp, sizeof logp, logp, "/", name);
    path3(logp, sizeof logp, logp, ".log", "");
    if (v->outfd >= 0) svc_out_close(v, now);   /* the last run's pipe, still held by something it started */
    /* its output through a pipe this daemon reads (svc_read: the log stays capped while it runs);
     * no pipe: straight into the log, as before */
    if (x_pipe(op) < 0) { op[0] = -1; lf = x_open(logp, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0600); }
    else lf = op[1];
    nice = svc_nice(mod, name);

    envp[ne++] = "PATH=/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin";
    envp[ne++] = "LD_LIBRARY_PATH=/vendor/lib:/system/lib";
    path3(envb[0], sizeof envb[0], "ANDROID_DATA=", data, "");
    path3(envb[1], sizeof envb[1], "HMGAPI_DATA=", data, "");
    path3(envb[2], sizeof envb[2], "HMGAPI_MOD=", mod, "");
    path3(envb[3], sizeof envb[3], "HMGAPI_MOD_DIR=" ROOTDIR "/mods/", mod, "");
    path3(envb[4], sizeof envb[4], "HMGAPI_SERVICE=", name, "");
    path3(envb[5], sizeof envb[5], "CLASSPATH=", path, "");
    for (i = 0; i < 6; i++) if (i < 5 || seq(kind, "jar")) envp[ne++] = envb[i];
    gid = svc_gid(mod, uid);
    /* a mod's lookups in its own process (bionic, not netd): the firewall sees them by its group, so they
     * go through home Wi-Fi or nowhere, never the car's cellular DNS */
    if (gid == MOD_GID || gid == HOME_GID) envp[ne++] = "ANDROID_DNS_MODE=local";
    for (i = 0; g_env && g_env[i] && ne < 108; i++) {
        if (spre(g_env[i], "PATH=") || spre(g_env[i], "LD_LIBRARY_PATH=") || spre(g_env[i], "LD_PRELOAD=")
            || spre(g_env[i], "ANDROID_DATA=") || spre(g_env[i], "CLASSPATH=") || spre(g_env[i], "ANDROID_DNS_MODE=")) continue;
        envp[ne++] = g_env[i];
    }
    envp[ne] = 0;
    if (seq(kind, "jar")) {
        static char nice[96];
        path3(nice, sizeof nice, "--nice-name=", mod, ".");
        path3(nice, sizeof nice, nice, name, "");
        argv[na++] = APP_PROCESS; argv[na++] = "/system/bin"; argv[na++] = nice; argv[na++] = (char *)cls;
    } else {
        argv[na++] = SH; argv[na++] = path;
    }
    for (i = 8; i < v->nf && na < SVC_FIELDS + 4; i++) argv[na++] = v->f[i];
    argv[na] = 0;

    if (x_pipe(go) < 0) { go[0] = go[1] = -1; }
    pid = x_fork();
    if (pid < 0) {
        if (lf >= 0) x_close(lf);
        if (op[0] >= 0) x_close(op[0]);
        if (go[0] >= 0) { x_close(go[0]); x_close(go[1]); }
        v->next = now + 5;
        return;
    }
    if (pid == 0) {
        sl nul = x_open("/dev/null", O_RDONLY, 0);
        char c;
        x_setsid();
        if (go[0] >= 0) {   /* wait until its pid is in services.status: it may ask hmgapid who it is at once */
            x_close(go[1]);
            while (x_read(go[0], &c, 1) == -EINTR) ;
            x_close(go[0]);
        }
        if (nul >= 0) x_dup2(nul, 0);
        if (lf >= 0) { x_dup2(lf, 1); x_dup2(lf, 2); }
        for (i = 3; i < 1024; i++) x_close(i);   /* only 0-2: not the other services' pipes, nor the daemon's socket */
        if (nice) {   /* lower first: a mod's loop must not starve the car's own processes */
            x_setpriority(0 /* PRIO_PROCESS */, 0, nice);
            x_ioprio_set(1 /* IOPRIO_WHO_PROCESS */, 0, (2 << 13) | 7);   /* best effort, level 7; errors ignored */
        }
        x_chdir(data);
        if (x_geteuid() == 0) {   /* off-car tests run unprivileged: no switch */
            /* A mod's service runs with MOD_GID or HOME_GID as its group (svc_gid): the firewall
             * (net.sh) tells mods' traffic from the car's own by it (iptables' owner match reads the
             * effective group), as root and system are shared. Real, effective and saved alike: with a
             * real group other than the effective one the kernel marks the exec secure (AT_SECURE), the
             * linker drops LD_LIBRARY_PATH and no System.loadLibrary finds its library (#378); and a
             * service that isn't root can't switch back to a group the firewall lets out. File access
             * goes by the effective and supplementary groups: its own stays a supplementary one. */
            if (uid != 0 && ng < 19) gids[ng++] = (u32)uid;
            if (uid != 0 || gid != uid) {
                if (x_setgroups(ng, gids) < 0 || x_setresgid(gid, gid, gid) < 0 || x_setresuid(uid, uid, uid) < 0) x_exit(126);
            }
        }
        x_execve(argv[0], argv, envp);
        x_exit(127);
    }
    if (lf >= 0) x_close(lf);
    v->outfd = op[0];
    v->win_start = now;
    v->win_bytes = 0;
    v->dropped = 0;
    v->pid = pid;
    v->state = S_RUN;
    v->started = now;
    v->next = 0;
    svc_log("service started, pid", v, pid);
    write_status();
    if (go[0] >= 0) { x_close(go[0]); x_write(go[1], "1", 1); x_close(go[1]); }
}

/* the home Wi-Fi keeper (HomeWifi): stopped, it gives the radio back (the client off, the hotspot on) */
static int is_wifi_keeper(const struct svc *v) { return seq(v->f[0], "hmgapi") && seq(v->f[1], "wifi"); }

/* one keeper at a time: switched off and on again, the new one waits until the old one has given the radio back */
static int wifi_ending(const struct svc *v)
{
    int i;
    if (!is_wifi_keeper(v)) return 0;
    for (i = 0; i < nsvc; i++) if (&svcs[i] != v && svcs[i].gone && svcs[i].pid > 0 && is_wifi_keeper(&svcs[i])) return 1;
    return 0;
}

static void svc_stop(struct svc *v, long now)
{
    if (v->pid > 0) {
        x_kill(-v->pid, SIGTERM);   /* its whole process group (setsid) */
        x_kill(v->pid, SIGTERM);
        /* the keeper waits up to 15 s each for the client to go off and the hotspot to come on (WifiAp): killed
           in between, it would leave the car with no hotspot until a restart */
        v->kill_at = now + (is_wifi_keeper(v) ? 45 : 5);
        v->stopping = 1;
    }
}

/* a child exited: a service's (1) or a worker's (0) */
static int svc_exited(sl pid, int st, long now)
{
    int i;
    for (i = 0; i < nsvc; i++) {
        struct svc *v = &svcs[i];
        int code = (st & 0x7f) == 0 ? (st >> 8) & 0xff : 128 + (st & 0x7f);
        if (v->pid != pid) continue;
        v->pid = 0;
        v->kill_at = 0;
        status_dirty = 1;
        svc_log("service exited, code", v, code);
        if (v->gone) return 1;
        if (v->stopping) { v->stopping = 0; if (v->state != S_WAIT) v->state = S_STOPPED; return 1; }
        if (seq(v->f[4], "yes")) {
            if (now - v->started >= 60) v->fails = 0;
            else v->fails++;
            if (v->fails >= 10) { v->state = S_FAILED; svc_log("service keeps exiting, given up", v, -1); return 1; }
            v->state = S_WAIT;
            v->next = now + (v->fails > 8 ? 300 : 1L << v->fails);
        } else {
            v->state = S_EXITED;
        }
        return 1;
    }
    return 0;
}

/* a service's mod: a mod id, or hmgapi for HMG-API's own (the vehicle service) */
static int svc_mod_ok(const char *mod)
{
    return valid_id(mod) || seq(mod, "hmgapi");
}

static int svc_valid(struct svc *v)
{
    const char *k;
    if (v->nf < 8 || !svc_mod_ok(v->f[0]) || !svc_name_ok(v->f[1])) return 0;
    if (!(seq(v->f[2], "root") || seq(v->f[2], "system") || spre(v->f[2], "app:"))) return 0;
    if (!(seq(v->f[3], "boot") || seq(v->f[3], "android") || seq(v->f[3], "manual")) || !(seq(v->f[4], "yes") || seq(v->f[4], "no"))) return 0;
    if (!(seq(v->f[5], "jar") || seq(v->f[5], "script"))) return 0;
    k = v->f[6];
    /* HMG-API's own services: only its jar, and the keepers the engine writes: the network keeper
     * (Network.java) and the home Wi-Fi keeper (HomeWifi.java), each under its own name */
    if (seq(v->f[0], "hmgapi")) return seq(v->f[5], "jar") ? seq(k, ENGINE_JAR)
        : (seq(v->f[1], "net") && seq(k, ROOTDIR "/state/net.sh")) || (seq(v->f[1], "wifi") && seq(k, ROOTDIR "/state/wifi.sh"));
    if (k[0] == '/' || sstr(k, "..")) return 0;
    return 1;
}

static struct svc *svc_find(const char *mod, const char *name)
{
    int i;
    for (i = 0; i < nsvc; i++) if (!svcs[i].gone && seq(svcs[i].f[0], mod) && seq(svcs[i].f[1], name)) return &svcs[i];
    return 0;
}

static void svc_reload(long now)
{
    static char want[16384], line[SVC_LINE];
    char *p;
    int i;
    if (read_small(ROOTDIR "/state/services.txt", want, sizeof want) < 0) want[0] = 0;
    if (safe_mode) {   /* HMG-API's own lines only */
        static char kept[16384];
        kept[0] = 0;
        for (p = want; *p; ) {
            char *e = p;
            ul n;
            while (*e && *e != '\n') e++;
            n = (ul)(e - p);
            if (n && n < SVC_LINE && spre(p, "hmgapi ")) { mcpy(line, p, n); line[n] = 0; apnd(kept, sizeof kept, line); }
            p = *e ? e + 1 : e;
        }
        mcpy(want, kept, slen(kept) + 1);
    }
    if (seq(want, svc_text)) return;
    mcpy(svc_text, want, slen(want) + 1);
    for (i = 0; i < nsvc; i++) {   /* no longer wanted (or changed): stop */
        if (!svcs[i].gone && !has_line(want, svcs[i].line)) {
            svcs[i].gone = 1;
            svc_stop(&svcs[i], now);
            svc_log("service no longer wanted", &svcs[i], -1);
        }
    }
    for (p = want; *p; ) {
        char *e = p;
        ul n;
        int dup = 0;
        while (*e && *e != '\n') e++;
        n = (ul)(e - p);
        if (n && n < SVC_LINE) {
            mcpy(line, p, n); line[n] = 0;
            for (i = 0; i < nsvc; i++) if (!svcs[i].gone && seq(svcs[i].line, line)) dup = 1;
            if (!dup && nsvc < MAX_SVC) {
                struct svc *v = &svcs[nsvc];
                mset(v, 0, sizeof *v);
                v->outfd = v->logfd = -1;
                mcpy(v->line, line, n + 1);
                svc_parse(v);
                if (svc_valid(v) && !svc_find(v->f[0], v->f[1])) {
                    v->state = seq(v->f[3], "manual") ? S_STOPPED : S_WAIT;   /* manual: only when asked (service-start) */
                    v->next = seq(v->f[3], "manual") ? 0 : now;
                    nsvc++;
                } else {
                    logline("service line refused:", line, -1, 0);
                }
            }
        }
        p = *e ? e + 1 : e;
    }
    status_dirty = 1;
}

/* requests from ops: ROOTDIR/state/ctl/<file> = "restart|stop|start <mod> <name>" */
static void svc_ctl(long now)
{
    static char buf[2048], req[256];
    sl d = x_open(ROOTDIR "/state/ctl", O_RDONLY | O_DIRECTORY | O_CLOEXEC, 0), n;
    if (d < 0) return;
    while ((n = x_getdents64(d, buf, sizeof buf)) > 0) {
        sl off = 0;
        while (off < n) {
            unsigned short rec = (unsigned short)((u8)buf[off + 16] | ((u8)buf[off + 17] << 8));
            char *name = buf + off + 19, p[256];
            off += rec;
            if (name[0] == '.' || sstr(name, ".tmp")) continue;
            path3(p, sizeof p, ROOTDIR "/state/ctl/", name, "");
            if (read_small(p, req, sizeof req) > 0) {
                char *f[3], *q = req;
                int k = 0;
                struct svc *v;
                while (k < 3 && *q) { f[k++] = q; while (*q && *q != ' ' && *q != '\n') q++; if (*q) *q++ = 0; }
                if (k == 3 && (v = svc_find(f[1], f[2])) != 0) {
                    if (seq(f[0], "stop")) { v->state = S_STOPPED; v->next = 0; svc_stop(v, now); }
                    else if (seq(f[0], "start") || seq(f[0], "restart")) {
                        v->fails = 0;
                        v->state = S_WAIT;
                        v->next = now;
                        if (v->pid > 0) svc_stop(v, now);   /* started again once it has exited */
                    }
                    svc_log(f[0], v, -1);
                    status_dirty = 1;
                }
            }
            x_unlink(p);
        }
    }
    x_close(d);
}

/* engine apps: install, turn on/off, remove the mods' own apps (needs Android up) */
static void apps_sync(void)
{
    static char *a[] = { APP_PROCESS, "/system/bin", "hmgapi.engine.Engine", "apps", 0 };
    static char *extra[] = { "CLASSPATH=" ENGINE_JAR, "ANDROID_ROOT=/system", "ANDROID_DATA=/data", 0 };
    sl pid = x_fork();
    if (pid != 0) {
        if (pid > 0) while (x_wait4(pid, 0, 0) == -EINTR) ;
        return;
    }
    if (x_fork() != 0) x_exit(0);
    x_setsid();
    x_exit(run_env(-1, a, extra, 1));
}

static void svc_tick(void)
{
    static long last;
    static char apps[8192];
    static long pub_check, pub_due, pub_wait;
    static unsigned long long pub_at;
    long now = x_time();
    int i;
    if (now == last) return;
    last = now;
    if (!android_up && now - last_android_check >= 5) {
        char v[16];
        char *a[] = { GETPROP, "sys.boot_completed", 0 };
        last_android_check = now;
        if (capture(a, v, sizeof v) > 0 && v[0] == '1') {
            android_up = 1;
            logline("Android is up", 0, -1, 0);
        }
    }
    if (exists(SAFEFILE) != safe_mode) {   /* turned on or off (the engine, or the file by hand) */
        safe_mode = !safe_mode;
        logline(safe_mode ? "safe mode on: mods' services stop" : "safe mode off: mods' services start", 0, -1, 0);
        publish_state();          /* the engine writes the state for it: apps, network rules, the public state */
        apps_sync_pending = 1;    /* mods' apps off (or on again) once Android is up */
    }
    /* a publish that failed or was cut off (the unit restarted in it), so the state never stays old:
     * now for one not seen before, then further and further apart (pub_run) */
    if (android_up && now >= pub_check) {
        unsigned long long left = pub_left();
        pub_check = now + PUB_RETRY / 5;
        if (left && (left != pub_at || now >= pub_due)) {
            pub_wait = left != pub_at ? PUB_RETRY : pub_wait < PUB_RETRY_MAX / 2 ? 2 * pub_wait : PUB_RETRY_MAX;
            pub_due = now + pub_wait;
            pub_start(1);   /* nothing more when one is running */
        }
        pub_at = left;
    }
    svc_reload(now);
    svc_ctl(now);
    /* the mods' apps, when the list changes (or first after Android is up) */
    if (android_up) {
        if (read_small(ROOTDIR "/state/apps.txt", apps, sizeof apps) < 0) apps[0] = 0;
        if (apps_sync_pending || !seq(apps, apps_synced)) {
            if (apps[0] || exists(ROOTDIR "/state/apps.json")) apps_sync();
            mcpy(apps_synced, apps, slen(apps) + 1);
            apps_sync_pending = 0;
        }
    }
    for (i = 0; i < nsvc; i++) {
        struct svc *v = &svcs[i];
        if (v->pid > 0 && v->kill_at && now >= v->kill_at) { x_kill(-v->pid, SIGKILL); x_kill(v->pid, SIGKILL); v->kill_at = 0; }
        if (v->outfd >= 0) svc_log_window(v, now, 0);   /* what a quiet minute left out gets said */
        if (v->gone && v->pid == 0) {   /* drop it */
            if (v->outfd >= 0) {   /* what's in its pipe first */
                struct { int fd; short ev, rev; } q = { v->outfd, POLLIN, 0 };
                int k;
                for (k = 0; k < 16 && v->outfd >= 0 && x_poll(&q, 1, 0) > 0; k++) svc_read(v, now);
            }
            svc_out_close(v, now);
            --nsvc;
            if (i != nsvc) mcpy(&svcs[i], &svcs[nsvc], sizeof svcs[i]);
            svc_parse(&svcs[i]);   /* field pointers point into its own buf: rebuild after the copy */
            i--;
            status_dirty = 1;
            continue;
        }
        if (v->state == S_WAIT && v->pid == 0 && v->next && now >= v->next && (seq(v->f[3], "boot") || android_up) && !wifi_ending(v)) svc_start(v, now);
    }
    {
        static int last_ble = -1;
        int ble = ble_enabled();
        if (ble != last_ble) { last_ble = ble; status_dirty = 1; }
    }
    if (status_dirty) write_status();
}

/* ops on services, from workers: a request file the daemon picks up within a second */
static int op_svc_ctl(int fd, const char *verb, const char *mod, const char *name)
{
    char p[128], line[200];
    line_t l;
    if (!svc_mod_ok(mod) || !svc_name_ok(name)) { say(fd, "bad mod or service name\n"); return 2; }
    x_mkdir(ROOTDIR "/state/ctl", 0700);
    l.n = 0; l.b[0] = 0;
    lput(&l, ROOTDIR "/state/ctl/"); lnum(&l, x_getpid());
    mcpy(p, l.b, l.n + 1);
    path3(line, sizeof line, verb, " ", mod);
    path3(line, sizeof line, line, " ", name);
    if (write_small(p, line) < 0) { say(fd, "can't ask the supervisor\n"); return 1; }
    say(fd, verb); say(fd, " "); say(fd, mod); say(fd, "/"); say(fd, name); say(fd, ": asked\n");
    return 0;
}

/* services status, all or one mod's */
static int op_services(int fd, const char *mod)
{
    static char st[8192];
    char *p;
    ul k = mod ? slen(mod) : 0;
    if (read_small(ROOTDIR "/state/services.status", st, sizeof st) < 0) st[0] = 0;
    for (p = st; *p; ) {
        char *e = p;
        while (*e && *e != '\n') e++;
        if (!mod || (spre(p, mod) && p[k] == ' ')) frame(fd, 'O', p, (u32)(e - p + (*e ? 1 : 0)));
        p = *e ? e + 1 : e;
    }
    return 0;
}

/* the end of a service's log (64 KB at most) */
static int op_svc_log(int fd, const char *mod, const char *name)
{
    static char buf[64 * 1024];
    char p[256];
    unsigned long long st[16];
    sl f, n;
    if (!svc_mod_ok(mod) || !svc_name_ok(name)) { say(fd, "bad mod or service name\n"); return 2; }
    path3(p, sizeof p, ROOTDIR "/logs/", mod, "/");
    path3(p, sizeof p, p, name, ".log");
    f = x_open(p, O_RDONLY | O_CLOEXEC, 0);
    if (f < 0) { say(fd, "no log yet\n"); return 1; }
    if (x_stat64(p, st) == 0 && (long long)st[6] > (long long)sizeof buf) {
        long long off = (long long)st[6] - (long long)sizeof buf;
        S5(140, f, (sl)(off >> 32), (sl)(off & 0xffffffff), (sl)&off, 0);   /* _llseek */
    }
    while ((n = x_read(f, buf, sizeof buf)) > 0) if (frame(fd, 'O', buf, (u32)n)) break;
    x_close(f);
    return 0;
}

/* USB sticks that hold a folder a mod named (state/usb.txt: "<mod> <folder>") */
static int op_usb(int fd, const char *mod)
{
    static const char *const mounts[] = { "/storage/usb0", "/storage/usb1", "/storage/usb2", 0 };
    static char want[4096];
    char *p;
    int m;
    ul k = mod ? slen(mod) : 0;
    if (read_small(ROOTDIR "/state/usb.txt", want, sizeof want) < 0) want[0] = 0;
    for (p = want; *p; ) {
        char *e = p, *sp = 0;
        while (*e && *e != '\n') { if (*e == ' ' && !sp) sp = e; e++; }
        if (sp && (!mod || ((ul)(sp - p) == k && spre(p, mod)))) {
            char folder[128];
            ul n = (ul)(e - sp - 1);
            if (n && n < sizeof folder) {
                mcpy(folder, sp + 1, n); folder[n] = 0;
                for (m = 0; mounts[m]; m++) {
                    char d[256];
                    path3(d, sizeof d, USBROOT, mounts[m], "/");
                    path3(d, sizeof d, d, folder, "");
                    if (isdir(d)) {
                        line_t l; l.n = 0; l.b[0] = 0;
                        if (!mod) { lput(&l, p); l.n = (ul)(sp - p); l.b[l.n] = 0; lput(&l, " "); }
                        lput(&l, mounts[m]); lput(&l, "/"); lput(&l, folder); lput(&l, "\n");
                        say(fd, l.b);
                    }
                }
            }
        }
        p = *e ? e + 1 : e;
    }
    return 0;
}

/* Vehicle readings (hmgapi.engine.Vehicle), from HMG-API's vehicle service. A mod gets
   only the ones it declared (state/vehicle.txt: "<mod> <reading>"); mod 0: any. */
static int op_vehicle(int fd, const char *mod, int argc, char **argv)
{
    static char want[8192], req[1024], buf[4096];
    struct sun a;
    int alen = sockaddr_of(&a, VEHICLE_SOCK), i, got;
    sl s, n;
    char last = 0;
    struct { sl sec, usec; } tv = { 3, 0 };
    path3(req, sizeof req, "read", "", "");
    if (mod && read_small(ROOTDIR "/state/vehicle.txt", want, sizeof want) < 0) want[0] = 0;
    for (i = 1; i < argc; i++) {
        const char *c;
        for (c = argv[i]; *c; c++) if (!((*c >= 'a' && *c <= 'z') || (*c >= '0' && *c <= '9') || *c == '.' || *c == '_')) break;
        if (*c || !argv[i][0] || slen(argv[i]) > 40) { say(fd, "bad reading name\n"); return 2; }
        if (mod) {
            char l[128];
            path3(l, sizeof l, mod, " ", argv[i]);
            if (!has_line(want, l)) {
                say(fd, "not declared in mod.json (vehicle read): ");
                say(fd, argv[i]);
                say(fd, "\n");
                return 13;
            }
        }
        if (slen(req) + slen(argv[i]) + 3 >= sizeof req) { say(fd, "too many readings\n"); return 2; }
        path3(req, sizeof req, req, " ", argv[i]);
    }
    path3(req, sizeof req, req, "\n", "");
    s = x_socket(1, 1 | 02000000, 0);
    if (s < 0) return 1;
    x_setsockopt((int)s, 1 /* SOL_SOCKET */, 20 /* SO_RCVTIMEO */, &tv, sizeof tv);
    if (x_connect(s, &a, alen) < 0) { x_close(s); say(fd, "the vehicle service isn't running (yet)\n"); return 69; }
    if (wall((int)s, req, slen(req))) { x_close(s); return 1; }
    got = 0;
    while ((n = x_read((int)s, buf, sizeof buf)) > 0) {
        last = buf[n - 1];
        got = 1;
        if (frame(fd, 'O', buf, (u32)n)) break;
    }
    x_close(s);
    /* the answer is whole lines in one write: a timeout after a whole answer isn't a failure
       (#145: the service's close didn't reach us, so every read ended on SO_RCVTIMEO) */
    if (n < 0 && got && last == '\n') return 0;
    return n < 0 ? 1 : 0;
}

/* The gear, for a restart (as hmgapi.engine.ParkGate): 1 in P, 0 not in P, -1 no reading (the
   vehicle service isn't up yet, or the car didn't answer: "-"). */
static int gear_park(void)
{
    static char buf[256];
    static const char req[] = "read gear.park\n";
    struct sun a;
    int alen = sockaddr_of(&a, VEHICLE_SOCK);
    sl s, n;
    ul got = 0;
    struct { sl sec, usec; } tv = { 3, 0 };
    s = x_socket(1, 1 | 02000000, 0);
    if (s < 0) return -1;
    x_setsockopt((int)s, 1 /* SOL_SOCKET */, 20 /* SO_RCVTIMEO */, &tv, sizeof tv);
    if (x_connect(s, &a, alen) < 0 || wall((int)s, req, sizeof req - 1)) { x_close(s); return -1; }
    while (got < sizeof buf - 1 && (n = x_read((int)s, buf + got, sizeof buf - 1 - got)) > 0) {
        got += (ul)n;
        if (buf[got - 1] == '\n') break;   /* one line; the service's close may not reach us (#145) */
    }
    x_close(s);
    buf[got] = 0;
    if (seq(buf, "gear.park 1\n")) return 1;
    if (seq(buf, "gear.park 0\n")) return 0;
    return -1;
}

/* read n bytes at off: how many there were */
static sl read_at(sl fd, ul off, unsigned char *b, ul n)
{
    sl got = 0, r;
    if (x_lseek(fd, (sl)off, 0) != (sl)off) return 0;
    while ((ul)got < n && (r = x_read(fd, b + got, n - (ul)got)) > 0) got += r;
    return got;
}
static ul le(const unsigned char *b, int n) { ul v = 0; while (n--) v = v << 8 | b[n]; return v; }

/* lib.sh's is_runnable: an ARM ELF32 binary in one piece. Its header (32-bit, little-endian, ARM,
   executable or shared), its program headers inside the file, at least one loaded segment, and
   every loaded segment's bytes inside the file. "?ELF" first isn't enough: a write cut off
   part-way leaves that. Nothing 16 MiB or larger counts (no app_process is), as in lib.sh. */
static int is_elf(const char *p)
{
    unsigned char h[52], ph[32], c;
    ul phoff, phnum, i, off, sz;
    int ok = 0, load = 0;
    sl fd = x_open(p, O_RDONLY | O_CLOEXEC, 0);
    if (fd < 0) return 0;
    if (read_at(fd, 0, h, 52) != 52) goto out;
    if (h[0] != 0x7f || h[1] != 'E' || h[2] != 'L' || h[3] != 'F' || h[4] != 1 || h[5] != 1 || h[6] != 1) goto out;
    if ((h[16] != 2 && h[16] != 3) || h[17] || le(h + 18, 2) != 40 || le(h + 42, 2) != 32) goto out;
    if (h[31] || h[45]) goto out;
    phoff = le(h + 28, 4); phnum = h[44];
    if (phnum < 1 || phnum > 64) goto out;
    for (i = 0; i < phnum; i++)
        if (read_at(fd, phoff + i * 32, ph, 32) != 32) goto out;   /* all of them inside the file */
    for (i = 0; i < phnum; i++) {
        read_at(fd, phoff + i * 32, ph, 32);
        if (le(ph, 4) != 1) continue;   /* PT_LOAD */
        load = 1;
        if (ph[7] || ph[19]) goto out;
        off = le(ph + 4, 4); sz = le(ph + 16, 4);
        if (sz && read_at(fd, off + sz - 1, &c, 1) != 1) goto out;
    }
    ok = load;
out:
    x_close(fd);
    return ok;
}

/* grep -q: the file holds the bytes of s (at most 64 of them) somewhere */
static int file_has(const char *p, const char *s)
{
    static char b[4096 + 64];
    ul m = slen(s), keep = 0, len, i, j;
    sl fd = x_open(p, O_RDONLY | O_CLOEXEC, 0), n;
    if (fd < 0) return 0;
    while ((n = x_read(fd, b + keep, 4096)) > 0) {
        len = keep + (ul)n;
        for (i = 0; i + m <= len; i++) {
            for (j = 0; j < m && b[i + j] == s[j]; j++) ;
            if (j == m) { x_close(fd); return 1; }
        }
        keep = len < m - 1 ? len : m - 1;   /* a match across two reads */
        for (i = 0; i < keep; i++) b[i] = b[len - keep + i];
    }
    x_close(fd);
    return 0;
}

/* lib.sh's is_livepatch_script: NEMESIS 1.17's LivePatch script, by its first two lines */
static int is_livepatch(const char *p)
{
    static const char l1[] = "#!/system/bin/sh", l2[] = "# NEMESIS LivePatch";
    char b[256];
    sl fd = x_open(p, O_RDONLY | O_CLOEXEC, 0), n;
    ul i = 0, j, e;
    if (fd < 0) return 0;
    n = x_read(fd, b, sizeof b - 1);
    x_close(fd);
    if (n <= 0) return 0;
    b[n] = 0;
    for (e = 0; b[e] && b[e] != '\n'; e++) ;   /* read -r: trailing blanks go */
    j = e;
    while (j > 0 && (b[j - 1] == ' ' || b[j - 1] == '\t')) j--;
    if (j != sizeof l1 - 1) return 0;
    for (; i < j; i++) if (b[i] != l1[i]) return 0;
    if (b[e] != '\n') return 0;
    for (e++; b[e] == ' ' || b[e] == '\t'; e++) ;   /* and leading ones */
    for (i = 0; l2[i]; i++) if (b[e + i] != l2[i]) return 0;
    return 1;
}

/* a binary that isn't HMG-API's wrapper (what a wrapper can run) */
static int zygote_stock(const char *p) { return is_elf(p) && !file_has(p, "app_process.hmgapi-stock"); }

/* lib.sh's zygote_lost, which the install, the uninstall and the USB sticks run: why the next
   start would run no zygote (#397), or 0. NEMESIS 1.17's LivePatch script at app_process runs
   app_process.real; with NEMESIS there, .real may be what runs next. HMG-API's wrapper runs its
   stock copy, and 2.0's falls back to the one in /data. Keep the two in step. */
static const char *zygote_lost(void)
{
    static const char *f[] = { SYSTEMDIR "/bin/app_process", SYSTEMDIR "/bin/app_process.real" };
    static const char *bad[] = {
        "/system/bin/app_process isn't a binary, so nothing would start Android",
        "/system/bin/app_process.real isn't a binary, so nothing would start Android" };
    static const char *wrap[] = {
        "/system/bin/app_process is HMG-API's wrapper with no stock app_process it can run (https://github.com/Open-HMG/HMG-API/issues/397)",
        "/system/bin/app_process.real is HMG-API's wrapper with no stock app_process it can run (https://github.com/Open-HMG/HMG-API/issues/397)" };
    int from = 0, to = 0, i;
    if (is_livepatch(f[0])) from = to = 1;
    else if ((exists(SYSTEMDIR "/xbin/nemesis") || exists(SYSTEMDIR "/app/NEMESIS.apk")) && exists(f[1])) to = 1;
    for (i = from; i <= to; i++) {
        if (!is_elf(f[i])) return bad[i];
        if (!file_has(f[i], "app_process.hmgapi-stock")) continue;
        if (zygote_stock(SYSTEMDIR "/bin/app_process.hmgapi-stock")) continue;
        if (file_has(f[i], "/data/hmgapi/stock/system/bin/app_process")
            && zygote_stock(ROOTDIR "/stock/system/bin/app_process")) continue;
        return wrap[i];
    }
    return 0;
}

/* An HMG-API install or uninstall is running: its lock names a live process whose command line has
   one of the two scripts, lib.sh's lock_live (the engine's InstallLock and boot.sh have the same
   test). A lock left by a script that was killed, or whose pid is another process now, is none. */
static int install_running(void)
{
    char pid[16], p[64];
    int i = 0;
    if (!exists(INSTALL_LOCK)) return 0;
    if (read_small(INSTALL_LOCK "/pid", pid, sizeof pid) <= 0) {
        sleep_ms(1000);   /* just taken, or cut off before its pid was written: asked once more, as install_lock does */
        if (read_small(INSTALL_LOCK "/pid", pid, sizeof pid) <= 0) return 0;
    }
    while (pid[i] >= '0' && pid[i] <= '9') i++;
    pid[i] = 0;
    if (!i) return 0;
    path3(p, sizeof p, PROCDIR "/", pid, "/cmdline");
    return file_has(p, "install.sh");
}

static int install_held(int fd)
{
    say(fd, "not restarting: an HMG-API install or uninstall is running, and a restart would cut it off half done. Wait for it to finish, then restart.\n");
    return 77;
}

/* A restart only in P: it takes the reverse camera's picture away for about a minute (Android
   shows it on these units), and a driver may be about to reverse. Not in P: refused (75), no
   override. No reading: refused (76) unless the caller says to go on, after asking the owner
   (the HMG-API app) or deciding it can't (boot.sh waits instead). Never when the next start
   would run no zygote (78, no override: the head unit wouldn't come back, #397); the owner's
   help request comes first, and a restart by hand stays the owner's.
   Never while an install or uninstall runs (77, lib.sh's LOCK_HELD, no override): it would be cut
   off half done. Asked first: until it has ended, what zygote_lost sees isn't how it leaves the
   unit, and 78 would end boot.sh's wait for good. And again right before the restart: the gear's
   answer can take seconds, and one may have started since. */
static int op_reboot(int fd, int unknown_ok)
{
    char *a[] = { REBOOT, 0 };
    const char *lost;
    int g;
    if (install_running()) return install_held(fd);
    lost = zygote_lost();
    if (lost) {
        say(fd, "not restarting: Android may not start again as the head unit is now (");
        say(fd, lost);
        say(fd, "). Don't restart the head unit: ask for help at github.com/Open-HMG/HMG-API first.\n");
        return 78;
    }
    g = gear_park();
    if (g == 0) {
        say(fd, "not restarting: the car isn't in P (a restart takes the reverse camera's picture away for about a minute). Shift to P first.\n");
        return 75;
    }
    if (g < 0 && !unknown_ok) {
        say(fd, "not restarting: the gear can't be read, so hmgapid can't check that the car is in P. With the car in P: reboot --gear-unknown-ok\n");
        return 76;
    }
    if (install_running()) return install_held(fd);
    say(fd, "restarting\n");
    return run(fd, a);
}

/* A vehicle command (hmgapi.engine.Vehicle.COMMANDS) through HMG-API's vehicle service,
   which applies its guard. A mod only the ones it declared (state/commands.txt:
   "<mod> <command>"); mod 0 (root, HMG-API's app): any, as "-". */
static int op_vehicle_do(int fd, const char *mod, int argc, char **argv)
{
    static char want[4096], req[512], buf[1024];
    struct sun a;
    int alen = sockaddr_of(&a, VEHICLE_SOCK), i;
    sl s, n;
    struct { sl sec, usec; } tv = { 10, 0 };
    for (i = 1; i < argc; i++) {
        const char *c;
        for (c = argv[i]; *c; c++) if (!((*c >= 'a' && *c <= 'z') || (*c >= '0' && *c <= '9') || *c == '_' || *c == '-')) break;
        if (*c || !argv[i][0] || slen(argv[i]) > 32) { say(fd, "bad command or argument\n"); return 2; }
    }
    if (mod) {
        char l[128];
        if (read_small(ROOTDIR "/state/commands.txt", want, sizeof want) < 0) want[0] = 0;
        path3(l, sizeof l, mod, " ", argv[1]);
        if (!has_line(want, l)) {
            say(fd, "not declared in mod.json (vehicle commands): ");
            say(fd, argv[1]);
            say(fd, "\n");
            return 13;
        }
    }
    path3(req, sizeof req, "do ", mod ? mod : "-", "");
    for (i = 1; i < argc; i++) path3(req, sizeof req, req, " ", argv[i]);
    path3(req, sizeof req, req, "\n", "");
    s = x_socket(1, 1 | 02000000, 0);
    if (s < 0) return 1;
    x_setsockopt((int)s, 1, 20 /* SO_RCVTIMEO */, &tv, sizeof tv);
    if (x_connect(s, &a, alen) < 0) { x_close(s); say(fd, "the vehicle service isn't running (yet)\n"); return 69; }
    if (wall((int)s, req, slen(req))) { x_close(s); return 1; }
    n = x_read((int)s, buf, sizeof buf - 1);
    x_close(s);
    if (n <= 0) { say(fd, "no answer from the vehicle service\n"); return 1; }
    buf[n] = 0;
    say(fd, buf);
    return spre(buf, "ok") ? 0 : 1;
}

/* The MICOM recorder (hmgapi.vehicle.MicomWatch, in the vehicle service): "all", or
   category ids in hex; "off". No argument: what it watches. Frames go to
   logs/hmgapi/micom.log (micom-log). Listening only. */
static int op_micom_watch(int fd, int argc, char **argv)
{
    static char cur[256];
    char want[256];
    int i;
    if (argc == 1) {
        if (read_small(ROOTDIR "/state/micom-watch.txt", cur, sizeof cur) < 0) say(fd, "off\n");
        else { say(fd, cur); say(fd, "\n"); }
        return 0;
    }
    if (seq(argv[1], "off")) {
        x_unlink(ROOTDIR "/state/micom-watch.txt");
        publish_state();
        say(fd, "off\n");
        return 0;
    }
    want[0] = 0;
    for (i = 1; i < argc; i++) {
        const char *c = argv[i];
        int hex = !seq(c, "all");
        if (hex) {
            if (spre(c, "0x")) c += 2;
            if (!*c || slen(c) > 2) { say(fd, "micom-watch all | <category id in hex>... | off\n"); return 2; }
            for (; *c; c++) if (!((*c >= '0' && *c <= '9') || (*c >= 'a' && *c <= 'f'))) { say(fd, "categories are hex ids (88 = HEV)\n"); return 2; }
            if (seq(argv[i], "c5") || seq(argv[i], "0xc5")) { say(fd, "c5 (telematics: identity, account, phone numbers) is never watched\n"); return 13; }
        }
        path3(want, sizeof want, want, i > 1 ? " " : "", argv[i]);
    }
    if (write_small(ROOTDIR "/state/micom-watch.txt", want) < 0) { say(fd, "can't save it\n"); return 1; }
    publish_state();   // the vehicle service (always running) picks the watch up
    say(fd, want);
    say(fd, "\n");
    return 0;
}

/* The owner's switches, read by the vehicle service (settings/allow/<what>): startup_notice
   (mods may dismiss the startup notice), block_ambient_light (no mod may change the
   ambient light). Both off unless the owner turns them on. No argument: whether it's on. */
/* the owner's answer for a mod's command: cmd.<mod>.<command> (allowed), nocmd.<mod>.<command> (not) */
static int answer_name(const char *n)
{
    if (!(spre(n, "cmd.") || spre(n, "nocmd."))) return 0;
    return valid_id(n) && slen(n) < 100;
}

/* allow commands_reset on: forget every answer (mods' commands are refused until the owner allows them again) */
static int forget_answers(int fd)
{
    static char buf[4096];
    sl d = x_open(ROOTDIR "/settings/allow", O_RDONLY | O_DIRECTORY | O_CLOEXEC, 0), n;
    if (d >= 0) {
        while ((n = x_getdents64(d, buf, sizeof buf)) > 0) {
            sl off = 0;
            while (off < n) {
                unsigned short rec = (unsigned short)((u8)buf[off + 16] | ((u8)buf[off + 17] << 8));
                char *name = buf + off + 19, p[160];
                off += rec;
                if (!answer_name(name)) continue;
                path3(p, sizeof p, ROOTDIR "/settings/allow/", name, "");
                x_unlink(p);
            }
        }
        x_close(d);
    }
    logline("owner reset", "command answers", -1, 0);
    say(fd, "forgotten\n");
    return 0;
}

/* Does the keeper's script (state/wifi.sh) know this verb? One from an older HMG-API, still there
 * until the engine writes the new one, takes a word it doesn't know for the service's own argument:
 * it would run a second keeper here. */
#define WIFI_PROJECTION "    projection) projection \"$2\"; exit $? ;;"   /* the script's lines (HomeWifi.java) */
#define WIFI_SCAN "    scan) scan \"$2\"; exit $? ;;"   /* current and use came with it */
static int wifi_keeper_knows(const char *line)
{
    static char script[128 * 1024];
    return read_small(ROOTDIR "/state/wifi.sh", script, sizeof script) > 0 && has_line(script, line);
}

/* ---------------- Wi-Fi interfaces and the driver's flow control ----------------
 * For a hotspot next to the car's own Wi-Fi client: an extra interface created as a station, which
 * hostapd then switches to AP (one created directly as an AP never comes up on these units), and the
 * driver's proptx flow control, which has to be off for that hotspot's WPA handshake to get through.
 * Root and shell only:
 *   wifi iface list | add <parent> <name> | del <name>   (nl80211; MACs shown as their last 2 bytes)
 *   wifi dhd get <name> | set proptx|ptxmode <n>       (the driver's own variables, on wlan0)
 *   wifi wl get chanspec [interface] | decode <hex>     (the chip's channel and width, read only) */
#define NLA_ALIGN4(n) (((n) + 3) & ~3)
struct nlh { u32 len; u16 type; u16 flags; u32 seq; u32 pid; };
struct nla { u16 len; u16 type; };
struct sa_nl { u16 family; u16 pad; u32 pid; u32 groups; };
static u8 wmsg[512] __attribute__((aligned(4)));
static u8 wrx[16384] __attribute__((aligned(4)));
static int wmlen, wnl = -1;
static u32 wseq = 1;
static u16 wfam;
static struct { char name[17]; u32 ifindex, type, wiphy; u8 mac[6]; int have, have_mac, have_wiphy; } wcur;
static const char *wwant;
static int wfound, wprint, wout, wf_have_mac;
static u32 wf_ifindex, wf_wiphy;
static u8 wf_mac[6];

static const char *w_errname(int e)
{
    switch (e) {
    case 1: return "EPERM"; case 12: return "ENOMEM"; case 16: return "EBUSY"; case 17: return "EEXIST";
    case 19: return "ENODEV"; case 22: return "EINVAL"; case 23: return "ENFILE"; case 25: return "ENOTTY";
    case 38: return "ENOSYS"; case 93: return "EPROTONOSUPPORT"; case 95: return "EOPNOTSUPP";
    case 97: return "EAFNOSUPPORT"; case 110: return "ETIMEDOUT";
    }
    return "";
}
static int w_err(int fd, const char *what, sl e)
{
    line_t l; l.n = 0; l.b[0] = 0;
    lput(&l, what); lput(&l, ": error "); lnum(&l, e);
    if (e < 0 && *w_errname((int)-e)) { lput(&l, " ("); lput(&l, w_errname((int)-e)); lput(&l, ")"); }
    lput(&l, "\n");
    say(fd, l.b);
    return 1;
}
static void w_start(u16 type, u16 flags, u8 cmd)
{
    struct nlh *h = (struct nlh *)wmsg;
    mset(wmsg, 0, sizeof wmsg);
    h->type = type; h->flags = 1 /* NLM_F_REQUEST */ | flags; h->seq = ++wseq;
    wmsg[16] = cmd; wmsg[17] = 1;   /* genl header: cmd, version */
    wmlen = 20;
}
static void w_attr(u16 type, const void *d, int n)
{
    struct nla *a = (struct nla *)(wmsg + wmlen);
    a->len = (u16)(4 + n); a->type = type;
    mcpy(wmsg + wmlen + 4, d, (ul)n);
    wmlen += NLA_ALIGN4(4 + n);
}
static void w_attr32(u16 type, u32 v) { w_attr(type, &v, 4); }
static void w_attrstr(u16 type, const char *s) { w_attr(type, s, slen(s) + 1); }

/* send wmsg; each reply message's attributes to cb, end() after each; 0 or the kernel's -errno */
static sl w_talk(void (*cb)(u16 type, u8 *d, int n), void (*end)(void))
{
    struct nlh *h = (struct nlh *)wmsg;
    sl n;
    h->len = (u32)wmlen;
    n = S4(289, wnl, wmsg, wmlen, 0);   /* send: the socket is connected to the kernel */
    if (n < 0) return n;
    for (;;) {
        struct { int fd; short ev, rev; } p;
        int off = 0;
        p.fd = wnl; p.ev = POLLIN; p.rev = 0;
        n = x_poll(&p, 1, 5000);
        if (n == -EINTR) continue;
        if (n <= 0) return -110;
        n = S4(291, wnl, wrx, sizeof wrx, 0);
        if (n < 0) return n;
        while (off + 16 <= n) {
            struct nlh *r = (struct nlh *)(wrx + off);
            if (r->len < 16 || off + (int)r->len > n) return -22;
            if (r->seq == h->seq) {
                if (r->type == 2 /* NLMSG_ERROR */) return *(int *)(wrx + off + 16);   /* 0: the ACK */
                if (r->type == 3 /* NLMSG_DONE */) return 0;
                if (cb) {
                    int q = off + 20, e = off + (int)r->len;
                    while (q + 4 <= e) {
                        struct nla *a = (struct nla *)(wrx + q);
                        if (a->len < 4 || q + a->len > e) break;
                        cb(a->type & 0x3fff, wrx + q + 4, a->len - 4);
                        q += NLA_ALIGN4(a->len);
                    }
                    if (end) end();
                }
                if (!(r->flags & 2 /* NLM_F_MULTI */) && !(h->flags & 4 /* NLM_F_ACK */)) return 0;
            }
            off += NLA_ALIGN4(r->len);
        }
    }
}
static void w_fam_cb(u16 type, u8 *d, int n) { if (type == 1 /* CTRL_ATTR_FAMILY_ID */ && n >= 2) wfam = *(u16 *)d; }
static int w_open(int fd)
{
    struct sa_nl a;
    sl r;
    wnl = (int)x_socket(16 /* AF_NETLINK */, 3 /* SOCK_RAW */ | O_CLOEXEC, 16 /* NETLINK_GENERIC */);
    if (wnl < 0) return w_err(fd, "nl80211", wnl);
    mset(&a, 0, sizeof a); a.family = 16;
    if ((r = x_bind(wnl, &a, sizeof a)) < 0 || (r = x_connect(wnl, &a, sizeof a)) < 0) { x_close(wnl); wnl = -1; return w_err(fd, "nl80211", r); }
    wfam = 0;
    w_start(16 /* GENL_ID_CTRL */, 0, 3 /* CTRL_CMD_GETFAMILY */);
    w_attrstr(2 /* CTRL_ATTR_FAMILY_NAME */, "nl80211");
    r = w_talk(w_fam_cb, 0);
    if (r < 0 || !wfam) { x_close(wnl); wnl = -1; return w_err(fd, "nl80211 (no wireless driver?)", r < 0 ? r : -19); }
    return 0;
}
static const char *w_tname(u32 t)
{
    switch (t) {
    case 1: return "adhoc"; case 2: return "station"; case 3: return "ap"; case 6: return "monitor";
    case 8: return "p2p_client"; case 9: return "p2p_go"; case 10: return "p2p_device";
    }
    return "other";
}
static void w_if_cb(u16 type, u8 *d, int n)
{
    int i;
    if (type == 3 && n >= 4) { wcur.ifindex = *(u32 *)d; wcur.have = 1; }                   /* IFINDEX */
    else if (type == 4) { for (i = 0; i < n && i < 16 && d[i]; i++) wcur.name[i] = (char)d[i]; wcur.name[i] = 0; }
    else if (type == 5 && n >= 4) wcur.type = *(u32 *)d;                                       /* IFTYPE */
    else if (type == 1 && n >= 4) { wcur.wiphy = *(u32 *)d; wcur.have_wiphy = 1; }            /* WIPHY */
    else if (type == 6 && n >= 6) { mcpy(wcur.mac, d, 6); wcur.have_mac = 1; }                /* MAC */
}
static void w_hex2(line_t *l, u8 v) { char t[3]; t[0] = "0123456789abcdef"[v >> 4]; t[1] = "0123456789abcdef"[v & 15]; t[2] = 0; lput(l, t); }
static void w_if_end(void)
{
    if (wcur.have && wprint) {
        line_t l; l.n = 0; l.b[0] = 0;
        lput(&l, wcur.name[0] ? wcur.name : "(no name)");
        lput(&l, " ifindex="); lnum(&l, wcur.ifindex);
        lput(&l, " type="); lput(&l, w_tname(wcur.type));
        if (wcur.have_wiphy) { lput(&l, " wiphy="); lnum(&l, wcur.wiphy); }
        if (wcur.have_mac) { lput(&l, " mac=..:"); w_hex2(&l, wcur.mac[4]); lput(&l, ":"); w_hex2(&l, wcur.mac[5]); }
        lput(&l, "\n");
        say(wout, l.b);
    }
    if (wcur.have && wwant && seq(wcur.name, wwant)) {
        wfound = 1; wf_ifindex = wcur.ifindex; wf_wiphy = wcur.have_wiphy ? wcur.wiphy : 0xffffffffu;
        wf_have_mac = wcur.have_mac; mcpy(wf_mac, wcur.mac, 6);
    }
    mset(&wcur, 0, sizeof wcur);
}
static sl w_dump(void)
{
    w_start(wfam, 0x300 /* NLM_F_DUMP */, 5 /* NL80211_CMD_GET_INTERFACE */);
    mset(&wcur, 0, sizeof wcur);
    return w_talk(w_if_cb, w_if_end);
}
/* 1 found, 0 not, -errno */
static sl w_find(const char *name)
{
    sl r;
    wwant = name; wfound = 0; wprint = 0;
    r = w_dump();
    wwant = 0;
    return r < 0 ? r : wfound;
}

static int wifi_iface(int fd, int argc, char **argv)
{
    sl r;
    int rc = 1;
    wout = fd;
    if (!((argc == 3 && seq(argv[2], "list")) || (argc == 5 && seq(argv[2], "add")) || (argc == 4 && seq(argv[2], "del")))) {
        say(fd, "usage: wifi iface list | add <parent> <name> | del <name>\n");
        return 2;
    }
    if (argc >= 4 && slen(argv[argc - 1]) > 15) { say(fd, "an interface name is 1 to 15 characters\n"); return 2; }
    if (w_open(fd)) return 1;
    if (seq(argv[2], "list")) {
        wprint = 1;
        r = w_dump();
        wprint = 0;
        rc = r < 0 ? w_err(fd, "list", r) : 0;
    } else if (seq(argv[2], "add")) {
        u8 mac[6];
        const char *parent = argv[3], *name = argv[4];
        if ((r = w_find(name)) != 0) { if (r < 0) rc = w_err(fd, "list", r); else say(fd, "that interface is already there\n"); goto out; }
        if ((r = w_find(parent)) <= 0) { if (r < 0) rc = w_err(fd, "list", r); else say(fd, "no such wireless interface\n"); goto out; }
        /* always a station (hostapd switches it to AP), with the parent's MAC, locally administered */
        mcpy(mac, wf_mac, 6);
        if (mac[0] & 2) mac[5] ^= 1; else mac[0] |= 2;
        w_start(wfam, 4 /* NLM_F_ACK */, 7 /* NL80211_CMD_NEW_INTERFACE */);
        if (wf_wiphy != 0xffffffffu) w_attr32(1, wf_wiphy); else w_attr32(3, wf_ifindex);
        w_attrstr(4, name);
        w_attr32(5, 2 /* NL80211_IFTYPE_STATION */);
        if (wf_have_mac) w_attr(6, mac, 6);
        wprint = 1;
        r = w_talk(w_if_cb, w_if_end);   /* the new interface, then the ACK */
        wprint = 0;
        if (r < 0) { rc = w_err(fd, "add", r); goto out; }
        if ((r = w_find(name)) <= 0) { if (r < 0) rc = w_err(fd, "list", r); else say(fd, "the kernel said yes, but the interface isn't listed\n"); goto out; }
        if (!wf_have_mac || (wf_mac[0] | wf_mac[1] | wf_mac[2] | wf_mac[3] | wf_mac[4] | wf_mac[5]) == 0)
            say(fd, "added, with no MAC (all zero): set one before using it\n");
        else
            say(fd, "added\n");
        rc = 0;
    } else {
        if ((r = w_find(argv[3])) <= 0) { if (r < 0) rc = w_err(fd, "list", r); else { say(fd, "not there\n"); rc = 0; } goto out; }
        w_start(wfam, 4, 8 /* NL80211_CMD_DEL_INTERFACE */);
        w_attr32(3, wf_ifindex);
        r = w_talk(0, 0);
        if (r < 0) { rc = w_err(fd, "del", r); goto out; }
        r = w_find(argv[3]);
        if (r > 0) say(fd, "the kernel said yes, but the interface is still listed (the driver may keep it until a restart)\n");
        else say(fd, "removed\n");
        rc = 0;
    }
out:
    x_close(wnl); wnl = -1;
    return rc;
}

/* the driver's own variables, through its private ioctl on wlan0 (DHD_GET_VAR 2, DHD_SET_VAR 3) */
static int wifi_dhd(int fd, int argc, char **argv)
{
    struct { char name[16]; void *data; char pad[12]; } ifr;
    struct { u32 cmd; void *buf; u32 len; u8 set; u8 p[3]; u32 used; u32 needed; u32 driver; } ioc;
    static u8 b[64];
    int set = argc == 5 && seq(argv[2], "set"), n, v = 0, s;
    sl r;
    line_t l;
    const char *name = argv[3];
    if (!((argc == 4 && seq(argv[2], "get")) || set)) { say(fd, "usage: wifi dhd get <name> | set proptx|ptxmode <n>\n"); return 2; }
    if (set && !seq(name, "proptx") && !seq(name, "ptxmode")) { say(fd, "only proptx and ptxmode may be set\n"); return 2; }
    n = slen(name);
    if (n < 1 || n > 32) { say(fd, "that name can't be used\n"); return 2; }
    if (set) {
        const char *p = argv[4];
        if (!*p) { say(fd, "a number, please\n"); return 2; }
        for (; *p; p++) { if (*p < '0' || *p > '9' || v > 100000) { say(fd, "a number, please\n"); return 2; } v = v * 10 + (*p - '0'); }
    }
    s = (int)x_socket(2, 2 | O_CLOEXEC, 0);
    if (s < 0) return w_err(fd, "dhd", s);
    mset(b, 0, sizeof b); mcpy(b, name, (ul)n);
    if (set) mcpy(b + n + 1, &v, 4);
    mset(&ioc, 0, sizeof ioc); mset(&ifr, 0, sizeof ifr);
    ioc.cmd = set ? 3 : 2; ioc.buf = b; ioc.len = set ? (u32)(n + 1 + 4) : sizeof b; ioc.set = (u8)set; ioc.driver = 0x00444944;
    mcpy(ifr.name, "wlan0", 5); ifr.data = &ioc;
    r = x_ioctl(s, 0x89F0 /* SIOCDEVPRIVATE */, &ifr);
    x_close(s);
    if (r < 0) return w_err(fd, "dhd", r);
    if (set) { mset(b, 0, sizeof b); return wifi_dhd(fd, 4, (char *[]){ argv[0], argv[1], "get", (char *)name, 0 }); }
    l.n = 0; l.b[0] = 0;
    lput(&l, name); lput(&l, " "); lnum(&l, *(int *)b); lput(&l, "\n");
    say(fd, l.b);
    return 0;
}

/* a chanspec as channel and width: the control channel (the lowest 20 MHz one isn't always it), 20/40/80 MHz */
static void wl_chanspec(line_t *l, u32 v)
{
    static const char hx[] = "0123456789abcdef";
    u32 c = v & 0xff, bw = v & 0x3800, sb = (v & 0x0700) >> 8, ctl = c, band = v & 0xc000;
    const char *w = "?";
    char h[7] = "0x0000";
    int i;
    if (bw == 0x1000) w = "20";
    else if (bw == 0x1800) { w = "40"; ctl = c - 2 + 4 * sb; }
    else if (bw == 0x2000) { w = "80"; ctl = c - 6 + 4 * sb; }
    for (i = 0; i < 4; i++) h[5 - i] = hx[(v >> (4 * i)) & 15];
    lput(l, "chanspec "); lput(l, h); lput(l, " channel "); lnum(l, (sl)ctl); lput(l, " width "); lput(l, w);
    lput(l, " band "); lput(l, band == 0xc000 ? "5" : band == 0 ? "2.4" : "?"); lput(l, "\n");
}

/* the chip's own variables, read only (WLC_GET_VAR 262 through the driver's private ioctl): chanspec */
static int wifi_wl(int fd, int argc, char **argv)
{
    struct { char name[16]; void *data; char pad[12]; } ifr;
    struct { u32 cmd; void *buf; u32 len; u8 set; u8 p[3]; u32 used; u32 needed; u32 driver; } ioc;
    static u8 b[64];
    const char *ifn = argc == 5 ? argv[4] : "wlan0";
    int s, n;
    sl r;
    line_t l;
    l.n = 0; l.b[0] = 0;
    if (argc == 4 && seq(argv[2], "decode")) {   /* the decoding alone (tests): a hex chanspec */
        const char *p = argv[3];
        u32 v = 0;
        if (p[0] == '0' && (p[1] == 'x' || p[1] == 'X')) p += 2;
        if (!*p) { say(fd, "a hex number, please\n"); return 2; }
        for (; *p; p++) {
            u32 d = (*p >= '0' && *p <= '9') ? (u32)(*p - '0') : (*p >= 'a' && *p <= 'f') ? (u32)(*p - 'a' + 10) : (*p >= 'A' && *p <= 'F') ? (u32)(*p - 'A' + 10) : 99;
            if (d > 15 || v > 0xfffff) { say(fd, "a hex number, please\n"); return 2; }
            v = v * 16 + d;
        }
        wl_chanspec(&l, v & 0xffff); say(fd, l.b);
        return 0;
    }
    if (!((argc == 4 || argc == 5) && seq(argv[2], "get"))) { say(fd, "usage: wifi wl get chanspec [interface] | decode <hex>\n"); return 2; }
    if (!seq(argv[3], "chanspec")) { say(fd, "only chanspec may be read\n"); return 2; }
    n = slen(ifn);
    if (n < 1 || n > 15) { say(fd, "an interface name is 1 to 15 characters\n"); return 2; }
    s = (int)x_socket(2, 2 | O_CLOEXEC, 0);
    if (s < 0) return w_err(fd, "wl", s);
    mset(b, 0, sizeof b); mcpy(b, "chanspec", 8);
    mset(&ioc, 0, sizeof ioc); mset(&ifr, 0, sizeof ifr);
    ioc.cmd = 262; ioc.buf = b; ioc.len = sizeof b; ioc.set = 0; ioc.driver = 0;
    mcpy(ifr.name, ifn, (ul)n); ifr.data = &ioc;
    r = x_ioctl(s, 0x89F0 /* SIOCDEVPRIVATE */, &ifr);
    x_close(s);
    if (r < 0) return w_err(fd, "wl", r);
    wl_chanspec(&l, *(u32 *)b & 0xffff); say(fd, l.b);
    return 0;
}

/* Apple's element for wireless CarPlay on an AP interface, for hostapd builds without apple_device_ie (tcc897x):
   the driver's own private command (SIOCDEVPRIVATE + 1, "add_ie <n> <OUI> <data>" / "del_ie ..."; n the frame:
   0 beacon, 1 probe response, 2 association response), as the tcc803x hostapd does with its apple_device_ie. The
   data is read from the keeper's root-only projection file (ie=), never from a command line, and never printed (on
   these builds it carries the car's Bluetooth address); what was added, and where, is kept in IE_SENT
   ("<interface> <data>") so del removes exactly that. wifi ie add <iface>: the old one off first, then the three;
   wifi ie del <iface>: the one added, if any, from the interface it went on. */
#define IE_FROM ROOTDIR "/wifi/ap2/projection"
#define IE_SENT ROOTDIR "/wifi/ap2/ie.sent"
/* the driver's answers besides its own errors (bcmdhd wl_android_priv_cmd: the ioctl returns 0 for all three, and
   only a command that ran clears the buffer's first byte). Both print the whole command to the kernel log, so
   ie_probe() sends one without the car's data first, and nothing with it unless that one ran */
#define IE_UNKNOWN (-95)    /* EOPNOTSUPP: the buffer starts "OK": the driver doesn't know the command */
#define IE_IGNORED (-100)   /* ENETDOWN: the buffer as it was sent: Wi-Fi off in the driver */
#define IE_ODD (-5)         /* EIO: any other answer */
#define IE_NODEV (-19)      /* ENODEV: no such interface */
#define IE_NOTTY (-25)      /* ENOTTY: an interface that takes no driver commands */
static int ie_hex(const char *h, int n)
{
    int i;
    if (n < 2 || n > 504 || (n & 1)) return 0;
    for (i = 0; i < n; i++) if (!((h[i] >= '0' && h[i] <= '9') || (h[i] >= 'a' && h[i] <= 'f') || (h[i] >= 'A' && h[i] <= 'F'))) return 0;
    return 1;
}
static int ie_ifname(const char *ifn)
{
    int i, n = (int)slen(ifn);
    if (n < 1 || n > 15) return 0;
    for (i = 0; i < n; i++) if (!((ifn[i] >= 'a' && ifn[i] <= 'z') || (ifn[i] >= '0' && ifn[i] <= '9'))) return 0;
    return 1;
}
#ifdef IE_FAKE
/* the tests' driver: IE_FAKE holds how it answers (ok, unknown, off, fail, nodev), IE_FAKE.log gets each command
   as the driver saw it, with its interface */
static sl ie_fake(const char *ifn, char *cmd)
{
    char m[16];
    sl f;
    int k = read_small(IE_FAKE, m, sizeof m);
    while (k > 0 && (m[k - 1] == '\n' || m[k - 1] == '\r')) m[--k] = 0;
    f = x_open(IE_FAKE ".log", O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0600);
    if (f >= 0) { wall((int)f, ifn, slen(ifn)); wall((int)f, " ", 1); wall((int)f, cmd, slen(cmd)); wall((int)f, "\n", 1); x_close(f); }
    if (seq(m, "ok")) { cmd[0] = 0; return 0; }
    if (seq(m, "unknown")) { cmd[0] = 'O'; cmd[1] = 'K'; cmd[2] = 0; return 0; }
    if (seq(m, "off")) return 0;
    if (seq(m, "fail")) return -22;
    return IE_NODEV;
}
#endif
/* one frame's add_ie/del_ie: 0 when the driver ran it, else the error (the driver's, or IE_*) */
static sl ie_cmd(const char *ifn, const char *verb, int frame, const char *data)
{
    struct { char name[16]; void *data; char pad[12]; } ifr;
    struct { char *buf; int used; int total; } pc;
    static char cmd[600];
    line_t l;
    sl r;
    int v = (int)slen(verb), i;
    l.n = 0; l.b[0] = 0;
    lput(&l, verb); lput(&l, " "); lnum(&l, frame); lput(&l, " 00A040 ");
    if (l.n + slen(data) + 1 > sizeof cmd) return -7;   /* E2BIG */
    mcpy(cmd, l.b, l.n); mcpy(cmd + l.n, data, slen(data) + 1);
#ifdef IE_FAKE
    (void)ifr; (void)pc;
    r = ie_fake(ifn, cmd);
#else
    {
        sl s = x_socket(2, 2 | O_CLOEXEC, 0);
        if (s < 0) return s;
        mset(&ifr, 0, sizeof ifr); mcpy(ifr.name, ifn, slen(ifn));
        pc.buf = cmd; pc.used = 0; pc.total = (int)slen(cmd) + 1; ifr.data = &pc;
        r = x_ioctl((int)s, 0x89F1 /* SIOCDEVPRIVATE + 1: the Android driver commands */, &ifr);
        x_close(s);
    }
#endif
    if (r >= 0) {
        if (cmd[0] == 0) r = 0;
        else if (cmd[0] == 'O' && cmd[1] == 'K' && cmd[2] == 0) r = IE_UNKNOWN;
        else {
            for (i = 0; i < v && cmd[i] == verb[i]; i++) ;
            r = i == v ? IE_IGNORED : IE_ODD;
        }
    }
    mset(cmd, 0, sizeof cmd);
    return r;
}
/* a del_ie with nothing of the car's in it: 0 when the driver runs the command (whatever it says about the element,
   which isn't there), else why nothing more goes to it */
static sl ie_probe(const char *ifn)
{
    sl r = ie_cmd(ifn, "del_ie", 0, "00");
    return r == IE_UNKNOWN || r == IE_IGNORED || r == IE_ODD || r == IE_NODEV || r == IE_NOTTY ? r : 0;
}
static void ie_why(line_t *l, sl r)
{
    if (r == IE_UNKNOWN) lput(l, "the Wi-Fi driver doesn't know add_ie/del_ie: Apple's element can't go on through it");
    else if (r == IE_IGNORED) lput(l, "the Wi-Fi driver ignored the command (Wi-Fi off in it?)");
    else if (r == IE_ODD) lput(l, "the Wi-Fi driver gave an answer HMG-API doesn't know");
    else if (r == IE_NODEV) lput(l, "no such interface");
    else if (r == IE_NOTTY) lput(l, "this interface takes no Wi-Fi driver commands");
    else { lput(l, "error "); lnum(l, r); }
}
static int wifi_ie(int fd, int argc, char **argv)
{
    static const char *frames[3] = { "beacon", "probe response", "association response" };
    static char f[2048], old[540];
    const char *ifn = argc == 4 ? argv[3] : "";
    char *d = 0, *od = 0;
    int i, k, ok = 0, gone = 0, add, kept = 0;
    sl r;
    line_t l;
    if (!(argc == 4 && (seq(argv[2], "add") || seq(argv[2], "del")))) { say(fd, "usage: wifi ie add|del <interface>\n"); return 2; }
    if (!ie_ifname(ifn)) { say(fd, slen(ifn) < 1 || slen(ifn) > 15 ? "an interface name is 1 to 15 characters\n" : "that interface name can't be used\n"); return 2; }
    add = seq(argv[2], "add");
    l.n = 0; l.b[0] = 0;
    /* the one added before, from where it went on: off only once the driver runs commands (else it may still be there,
       and stays on record) */
    k = read_small(IE_SENT, old, sizeof old);
    while (k > 0 && (old[k - 1] == '\n' || old[k - 1] == '\r')) old[--k] = 0;
    for (i = 0; i < k && old[i] != ' '; i++) ;
    if (i < k) { old[i] = 0; od = old + i + 1; }
    if (od && ie_ifname(old) && ie_hex(od, (int)slen(od))) {
        r = ie_probe(old);
        if (r == IE_NODEV) { x_unlink(IE_SENT); if (!add) lput(&l, "Apple's element: its interface is gone, and the element with it\n"); }
        else if (r < 0) {
            kept = 1;
            lput(&l, "Apple's element added before on "); lput(&l, old); lput(&l, " not taken off: "); ie_why(&l, r); lput(&l, " (kept on record)\n");
        } else {
            for (i = 0; i < 3; i++) if (ie_cmd(old, "del_ie", i, od) == 0) gone++;
            x_unlink(IE_SENT);
            if (!add) {
                lput(&l, "Apple's element "); lput(&l, gone ? "removed from " : "not on "); lput(&l, old);
                if (gone && gone < 3) lput(&l, " (some frames didn't have it)");
                lput(&l, "\n");
            }
        }
    } else if (k > 0) {
        x_unlink(IE_SENT);   /* not one of ours */
        if (!add) lput(&l, "no Apple element was added\n");
    } else if (!add) lput(&l, "no Apple element was added\n");
    mset(old, 0, sizeof old);
    if (!add) { say(fd, l.b); return kept; }
    if (kept) { say(fd, l.b); return 1; }
    k = read_small(IE_FROM, f, sizeof f);
    if (k < 0) { say(fd, "no projection network written yet (" IE_FROM ")\n"); return 1; }
    for (i = 0; i < k; i++) if ((i == 0 || f[i - 1] == '\n') && f[i] == 'i' && f[i + 1] == 'e' && f[i + 2] == '=') { d = f + i + 3; break; }
    if (d) { for (i = 0; d[i] && d[i] != '\n' && d[i] != '\r'; i++) ; d[i] = 0; }
    if (!d || !ie_hex(d, (int)slen(d))) { mset(f, 0, sizeof f); say(fd, "no Apple element in the projection network\n"); return 1; }
    /* nothing of the car's goes to a driver that would print it */
    r = ie_probe(ifn);
    if (r < 0) {
        mset(f, 0, sizeof f);
        l.n = 0; l.b[0] = 0;
        lput(&l, "Apple's element not added on "); lput(&l, ifn); lput(&l, ": "); ie_why(&l, r); lput(&l, "\n");
        say(fd, l.b);
        return 1;
    }
    l.n = 0; l.b[0] = 0;
    lput(&l, "Apple's element ("); lnum(&l, (sl)slen(d) / 2); lput(&l, " bytes) on "); lput(&l, ifn); lput(&l, ":");
    for (i = 0; i < 3; i++) {
        r = ie_cmd(ifn, "add_ie", i, d);
        lput(&l, i ? ", " : " "); lput(&l, frames[i]);
        if (r < 0) { lput(&l, " failed ("); ie_why(&l, r); lput(&l, ")"); } else { lput(&l, " ok"); ok++; }
    }
    lput(&l, "\n");
    if (ok) {
        static char rec[540];
        if (slen(ifn) + 1 + slen(d) + 1 <= sizeof rec) {
            mcpy(rec, ifn, slen(ifn)); rec[slen(ifn)] = ' '; mcpy(rec + slen(ifn) + 1, d, slen(d) + 1);
            if (write_small(IE_SENT, rec) < 0) lput(&l, "(what was added couldn't be kept: a del won't find it)\n");
            mset(rec, 0, sizeof rec);
        }
    }
    mset(f, 0, sizeof f);
    say(fd, l.b);
    return ok == 3 ? 0 : 1;
}

static int op_wifi_dev(int fd, int argc, char **argv)
{
    if (seq(argv[1], "ie")) return wifi_ie(fd, argc, argv);
    if (seq(argv[1], "wl")) return wifi_wl(fd, argc, argv);
    return seq(argv[1], "iface") ? wifi_iface(fd, argc, argv) : wifi_dhd(fd, argc, argv);
}

/* home Wi-Fi for HMG-API's app: wifi saved | seen | join <ssid> [key] | forget <ssid> | now [minutes] | back
 | move (the second hotspot to addresses the home network doesn't use)
 * (on request, in P; now 0: until out of P. The updater's way in later). scan [anyway|quiet]: a search now, up to
 * 20 s (each client has its own worker: nobody else waits), 3 when it would cut a phone, 4 when quiet and it would switch the radio; current: the network
 * joined; use <ssid>: home Wi-Fi on with that saved network. projection [anyway|off]: the
 * radio for wireless CarPlay and Android Auto, the only one that isn't the app's or root's alone
 * (hmgapi.hook.Wifi.takeForProjection: a projection app's process, and mods that ask). The keeper's
 * script does it (state/wifi.sh); the key goes in its environment (HMGAPI_WIFI_PSK), never on a command
 * line, which any process on the unit can read. */
static int op_wifi(int fd, int argc, char **argv)
{
    static char psk[200];
    char *a[6], *extra[2];
    unsigned long long st[16];
    int n = 0;
    const char *v = argv[1];
    if (!((seq(v, "saved") && argc == 2) || (seq(v, "seen") && argc == 2) || (seq(v, "join") && (argc == 3 || argc == 4))
          || (seq(v, "forget") && argc == 3) || (seq(v, "now") && argc <= 3) || (seq(v, "back") && argc == 2) || (seq(v, "move") && argc == 2)
          || (seq(v, "scan") && (argc == 2 || (argc == 3 && (seq(argv[2], "anyway") || seq(argv[2], "quiet"))))) || (seq(v, "current") && argc == 2)
          || (seq(v, "use") && argc == 3 && argv[2][0])
          || (seq(v, "projection") && (argc == 2 || (argc == 3 && (seq(argv[2], "anyway") || seq(argv[2], "off"))))))) {
        say(fd, "usage: wifi saved | seen | join <network> [key] | forget <network> | now [minutes] | back | move | scan [anyway|quiet] | current | use <network> | projection [anyway|off]\n");
        return 2;
    }
    if (x_stat64(ROOTDIR "/state/wifi.sh", st) != 0) {   /* never switched on, or switched on a moment ago (HomeWifi.SOON) */
        say(fd, x_stat64(ROOTDIR "/settings/allow/home_wifi", st) == 0
            ? "home Wi-Fi is on, but not set up yet: try again in a few seconds. If that doesn't help, turn it off and on again (HMG-API settings)\n"
            : "home Wi-Fi is off (HMG-API settings)\n");
        return 1;
    }
    if ((seq(v, "projection") && !wifi_keeper_knows(WIFI_PROJECTION))
        || ((seq(v, "scan") || seq(v, "current") || seq(v, "use")) && !wifi_keeper_knows(WIFI_SCAN))) { say(fd, "home Wi-Fi's keeper is from an older HMG-API (restart the head unit)\n"); return 1; }
    if (argc == 4 && slen(argv[3]) > 100) { say(fd, "that key is too long\n"); return 2; }
    a[n++] = SH; a[n++] = ROOTDIR "/state/wifi.sh"; a[n++] = argv[1];
    if (argc >= 3) a[n++] = argv[2];
    a[n] = 0;
    path3(psk, sizeof psk, "HMGAPI_WIFI_PSK=", argc == 4 ? argv[3] : "", "");
    extra[0] = psk; extra[1] = 0;
    n = run_env(fd, a, extra, 1);
    mset(psk, 0, sizeof psk);
    return n;
}

/* the projection hotspot on its own interface, tether (state/wifi.sh ap2 up | down | status): for HMG-API's Wi-Fi hooks in
 * system_server, while the keeper's ap2 mode is on, and root. Nothing else of the keeper. */
/* the WPA2 key HMG-API made for the owner's own hotspot when its settings have none (the keeper's ap2 up
   plain, wifi/ap2/plain.key, root-only): "key <key>", or that there's none. Printed only to root, shell
   and HMG-API's app, never to system_server or a mod, never written anywhere public. */
static int say_hotspot_key(int fd)
{
    char k[80];
    int n = read_small(ROOTDIR "/wifi/ap2/plain.key", k, sizeof k), i;
    while (n > 0 && (k[n - 1] == '\n' || k[n - 1] == '\r')) k[--n] = 0;
    for (i = 0; i < n; i++) if (k[i] < 0x21 || k[i] > 0x7e) n = -1;
    if (n < 8 || n > 63) { say(fd, "hotspot key: none made (the hotspot's own key is used, or it hasn't started yet)\n"); return 1; }
    say(fd, "hotspot key: ");
    say(fd, k);
    say(fd, "\n");
    return 0;
}

#ifndef SYSTEM_SERVER_CMD
#define SYSTEM_SERVER_CMD "system_server"   /* its /proc/<pid>/cmdline (argv[0]) */
#endif
static int g_peer;   /* the caller's pid (SO_PEERCRED), for the checks that need more than its uid */

/* the caller is system_server itself (uid 1000 alone is every system app too) */
static int peer_is_system_server(void)
{
    char p[48], c[96];
    line_t l;
    int n;
    l.n = 0; l.b[0] = 0;
    lput(&l, "/proc/"); lnum(&l, g_peer); lput(&l, "/cmdline");
    mcpy(p, l.b, l.n + 1);
    n = read_small(p, c, sizeof c);
    if (n <= 0) return 0;
#ifdef PEER_CMD_PAST_QEMU
    /* off-car tests only: an ARM client run by qemu through binfmt_misc shows qemu first */
    if (sstr(c, "qemu")) { int k = (int)slen(c) + 1; return k < n && seq(c + k, SYSTEM_SERVER_CMD); }
#endif
    return seq(c, SYSTEM_SERVER_CMD);   /* argv[0] ends at its NUL */
}

/* ap2 mode's default on this unit, as the engine wrote it (state/ap2.default): 'y' on (tcc803x), 'n' off (the
   others, an unreadable platform, none written), '-' no Wi-Fi */
static char ap2_default(void)
{
    char d[8];
    int n = read_small(ROOTDIR "/state/ap2.default", d, sizeof d);
    if (n >= 2 && d[0] == 'o' && d[1] == 'n') return 'y';
    if (n >= 4 && d[0] == 'n' && d[1] == 'o' && d[2] == 'n' && d[3] == 'e') return '-';
    return 'n';
}

/* ap2 mode, on or off, as the keeper's a2wish reads it (HomeWifi): the default, then the owner's switch: settings/allow/
   no_wifi_ap2 off, settings/allow/wifi_ap2 on (where the default is on, a leftover one just means on) */
static int ap2_on(void)
{
    unsigned long long st[16];
    char d = ap2_default();
    if (d == '-' || x_stat64(ROOTDIR "/settings/allow/no_wifi_ap2", st) == 0) return 0;
    return d == 'y' || x_stat64(ROOTDIR "/settings/allow/wifi_ap2", st) == 0;
}

/* a mark of the keeper's, "<boot id>[ <word>]": 1 none (absent, empty, "no"), 2 this boot's (its word in w, 8 bytes),
   0 an earlier boot's (or "before") */
static int boot_mark(const char *path, char *w)
{
    char j[64], b[64];
    int n = read_small(path, j, sizeof j), m = read_small("/proc/sys/kernel/random/boot_id", b, sizeof b), i = 0, k = 0;
    if (w) w[0] = 0;
    while (n > 0 && (j[n - 1] == '\n' || j[n - 1] == ' ')) n--;
    while (m > 0 && (b[m - 1] == '\n' || b[m - 1] == ' ')) m--;
    if (n <= 0) return 1;
    j[n] = 0;
    if (seq(j, "no")) return 1;
    if (m <= 0) return 0;
    while (i < n && i < m && j[i] == b[i]) i++;
    if (i < m || (i < n && j[i] != ' ')) return 0;
    if (w) { while (i < n && j[i] == ' ') i++; while (i < n && k < 7) w[k++] = j[i++]; w[k] = 0; }
    return 2;
}

/* the owner's option (settings/allow/ap2_after_wifi: the second hotspot starts after home Wi-Fi first connects), as the
   next start reads it: 0 off, or nothing to wait for: a second hotspot has started here before (wifi/ap2/gen, the keeper's a2pick) */
static int ap2_after_wifi(void)
{
    unsigned long long st[16];
    char g[16];
    return x_stat64(ROOTDIR "/settings/allow/ap2_after_wifi", st) == 0 && read_small(ROOTDIR "/wifi/ap2/gen", g, sizeof g) <= 0;
}

/* on, but not running yet: 1 with the restart after home Wi-Fi first connects (the owner's option), 2 with the next restart
   (that connection was made in this boot, or the option went off in it; or the keeper first started long after the boot, when the
   Wi-Fi hooks no longer look for it: wifi/ap2/late). 0: nothing's waited for, or it's off. As the keeper's a2first, a2later and
   a2late: the option counts from the next boot, this one's is in wifi/ap2/start once the keeper has run */
static int ap2_waiting(void)
{
    char w[8];
    int joined = boot_mark(ROOTDIR "/wifi/joined", 0), after = ap2_after_wifi(), wait = after;
    if (!ap2_on()) return 0;
    if (boot_mark(ROOTDIR "/wifi/ap2/start", w) == 2 && w[0]) wait = seq(w, "wait");
    if (!(wait && joined) && boot_mark(ROOTDIR "/wifi/ap2/late", 0) != 2) return 0;
    return after && joined == 1 ? 1 : 2;
}

static int op_ap2(int fd, const char *v, int whoami)
{
    unsigned long long st[16];
    int rc;
    /* up from the hooks is for projection: the keeper moves home Wi-Fi to 5 GHz, or pauses it, first;
       plain: the owner's own hotspot (Settings), on that interface with its own name and key */
    char *a[] = { SH, ROOTDIR "/state/wifi.sh", "ap2", seq(v, "plain") ? "up" : (char *)v,
                  seq(v, "up") ? "projection" : seq(v, "plain") ? "plain" : 0, 0 };
    if (seq(v, "default")) {   /* this unit's default, for the app's switch: on, off (its warning), none (no switch) */
        char d = ap2_default();
        say(fd, d == 'y' ? "on\n" : d == '-' ? "none\n" : "off\n");
        return 0;
    }
    if (seq(v, "waiting")) {
        int w = ap2_waiting();
        say(fd, w == 1 ? "after-wifi\n" : w == 2 ? "after-restart\n" : "no\n");
        return 0;
    }
    if (!seq(v, "up") && !seq(v, "plain") && !seq(v, "down") && !seq(v, "status") && !seq(v, "hooks")) { say(fd, "usage: ap2 up | plain | down | status | default | waiting | hooks\n"); return 2; }
    /* hooks: HMG-API's Wi-Fi hooks are in this boot (system_server, or root); without them the keeper keeps
       the car's own hotspot */
    if (seq(v, "hooks") && whoami != WHO_SYSTEM && whoami != WHO_ROOT) { say(fd, "not allowed\n"); return 13; }
    /* uid 1000: system_server only (the Wi-Fi hooks); the app: the owner's hotspot, stop and status, never the
       projection hotspot (that's the projection apps', through the hooks) */
    if (whoami == WHO_SYSTEM && !peer_is_system_server()) { say(fd, "not allowed\n"); return 13; }
    if (whoami == WHO_APP && seq(v, "up")) { say(fd, "not allowed (the app may start the owner's hotspot: ap2 plain)\n"); return 13; }
    if (x_stat64(ROOTDIR "/state/wifi.sh", st) != 0) { say(fd, "the Wi-Fi keeper isn't set up (HMG-API settings)\n"); return 1; }
    if ((seq(v, "up") || seq(v, "plain")) && !ap2_on()) {
        say(fd, "ap2 mode is off (hmgapid allow wifi_ap2 on): the second hotspot isn't started\n");
        return 1;
    }
    if ((seq(v, "up") || seq(v, "plain")) && (rc = ap2_waiting())) {   /* never without a restart; the car's own hotspot works meanwhile */
        say(fd, rc == 1 ? "not started: the second hotspot starts with the restart after home Wi-Fi first connects, as you chose (hmgapid allow ap2_after_wifi)"
                        : "not started: the second hotspot starts with the next restart");
        say(fd, ". Until then, use the hotspot in the car's own settings\n");
        return 1;
    }
    /* finished even when the caller goes away (a timeout, a killed client): a script cut off halfway would
       leave the hotspot half up and its lock behind */
    rc = run_env(fd, a, 0, 1);
    if (seq(v, "status") && whoami != WHO_SYSTEM) say_hotspot_key(fd);
    return rc;
}

/* allow wifi_ap2 [on|off]: ap2 mode now (ap2_on), and the owner's switch over the unit's default: on drops
   no_wifi_ap2 and writes wifi_ap2, off the other way round. Where the default is off (not tcc803x) on says so */
static int allow_ap2(int fd, int argc, char **argv)
{
    sl f;
    const char *on = ROOTDIR "/settings/allow/wifi_ap2", *off = ROOTDIR "/settings/allow/no_wifi_ap2";
    if (argc == 2) { say(fd, ap2_on() ? "on\n" : "off\n"); return 0; }
    if (!seq(argv[2], "on") && !seq(argv[2], "off")) { say(fd, "allow <what> on|off\n"); return 2; }
    if (seq(argv[2], "on") && ap2_default() == '-') { say(fd, "this head unit has no Wi-Fi: the second hotspot stays off\n"); return 1; }
    x_mkdir(ROOTDIR "/settings", 0700);
    x_mkdir(ROOTDIR "/settings/allow", 0700);
    x_unlink(seq(argv[2], "on") ? off : on);
    f = x_open(seq(argv[2], "on") ? on : off, O_WRONLY | O_CREAT | O_CLOEXEC, 0600);
    if (f < 0) { say(fd, "can't save it\n"); return 1; }
    x_close(f);
    logline(seq(argv[2], "on") ? "owner allowed" : "owner disallowed", "wifi_ap2", -1, 0);
    say(fd, argv[2]);
    say(fd, "\n");
    if (seq(argv[2], "on") && ap2_default() == 'n')
        say(fd, "warning: not yet tested on this head unit type. If the second hotspot can't start, the car's own hotspot is used until the next restart.\n");
    if (seq(argv[2], "on") && ap2_waiting())
        say(fd, ap2_waiting() == 1 ? "it starts with the restart after home Wi-Fi first connects (hmgapid allow ap2_after_wifi)\n" : "it starts with the next restart\n");
    return 0;
}

static int op_allow(int fd, int argc, char **argv)
{
    char p[160];
    unsigned long long st[16];
    if (seq(argv[1], "commands_reset") && argc == 3 && seq(argv[2], "on")) return forget_answers(fd);
    if (!seq(argv[1], "startup_notice") && !seq(argv[1], "block_ambient_light") && !seq(argv[1], "trust_commands")
        && !seq(argv[1], "ota_updates") && !seq(argv[1], "home_wifi") && !seq(argv[1], "ble") && !seq(argv[1], "wifi_ap2") && !seq(argv[1], "ap2_after_wifi") && !seq(argv[1], "hotspot_data") && !seq(argv[1], "hotspot_open")
        && !seq(argv[1], "testing_maps") && !seq(argv[1], "no_local_points") && !seq(argv[1], "no_base_state")
        && !seq(argv[1], "no_update_check") && !seq(argv[1], "auto_stage_updates") && !answer_name(argv[1])) {
        say(fd, "unknown switch (startup_notice, block_ambient_light, trust_commands, ota_updates, home_wifi, ble, wifi_ap2, ap2_after_wifi, hotspot_data, hotspot_open, testing_maps, no_local_points, no_base_state, "
                "no_update_check, auto_stage_updates, cmd.<mod>.<command>, "
                "nocmd.<mod>.<command>, commands_reset)\n");
        return 2;
    }
    if (seq(argv[1], "wifi_ap2")) return allow_ap2(fd, argc, argv);
    path3(p, sizeof p, ROOTDIR "/settings/allow/", argv[1], "");
    if (argc == 2) { say(fd, x_stat64(p, st) == 0 ? "on\n" : "off\n"); return 0; }
    if (seq(argv[2], "on")) {
        sl f;
        x_mkdir(ROOTDIR "/settings", 0700);
        x_mkdir(ROOTDIR "/settings/allow", 0700);
        f = x_open(p, O_WRONLY | O_CREAT | O_CLOEXEC, 0600);
        if (f < 0) { say(fd, "can't save it\n"); return 1; }
        x_close(f);
        logline("owner allowed", argv[1], -1, 0);
    } else if (seq(argv[2], "off")) {
        x_unlink(p);
        logline("owner disallowed", argv[1], -1, 0);
    } else {
        say(fd, "allow <what> on|off\n");
        return 2;
    }
    if (seq(argv[1], "ap2_after_wifi")) {   /* read by the keeper at its next start: nothing to publish */
        int w = ap2_waiting(), up = ap2_on(), on = seq(argv[2], "on"), first = ap2_after_wifi() && boot_mark(ROOTDIR "/wifi/joined", 0) == 1;
        say(fd, argv[2]);
        /* the second hotspot off: no restart starts it or makes it wait, so none is named (the app offers one for "next restart") */
        say(fd, w == 2 ? "\nthe second hotspot starts with the next restart\n"
              : on && !first && !up ? "\nnothing to wait for: the second hotspot or home Wi-Fi has already been in use on this head unit, so this changes nothing (the second hotspot is off)\n"
              : !up ? "\nsaved: it counts once the second hotspot is on\n"
              : !on ? "\nthe second hotspot starts right away\n"
              : !first ? "\nnothing to wait for: the second hotspot or home Wi-Fi has already been in use on this head unit, so the second hotspot starts right away\n"
              : w == 1 ? "\nthe second hotspot waits until home Wi-Fi has connected once, then starts with the restart after that\n"
              : "\nfrom the next restart, the second hotspot waits until home Wi-Fi has connected once\n");
        return 0;
    }
    if (seq(argv[1], "ble")) status_dirty = 1;
    /* what starts and stops by the published state (home Wi-Fi's keeper by services.txt, BLE by state.json): with the
       base state in no file changes, so no apply would publish it */
    publish_state();
    say(fd, argv[2]);
    say(fd, "\n");
    if (seq(argv[1], "home_wifi") && seq(argv[2], "on") && x_stat64(WIFI_CLIENT, st) != 0)
        say(fd, "the car's Wi-Fi client isn't on yet: apply the changes (hmgapid engine apply), then restart the head unit\n");
    return 0;
}

/* The owner's rule for when the car counts as parked (the "parked" car event; read by the
   vehicle service, hmgapi.vehicle.Parking): door (the default: off, in P, a door opened and
   then all four closed), closed (off, in P, all four closed), or <seconds> (10-1800: closed
   that long). settings/park_rule; no argument: the rule now. */
static int op_park_rule(int fd, int argc, char **argv)
{
    char cur[16];
    const char *r;
    int n = 0, i;
    if (argc == 1) {
        if (read_small(ROOTDIR "/settings/park_rule", cur, sizeof cur) <= 0) mcpy(cur, "door", 5);
        say(fd, cur);
        say(fd, "\n");
        return 0;
    }
    r = argv[1];
    if (!seq(r, "door") && !seq(r, "closed")) {
        for (i = 0; r[i]; i++) {
            if (r[i] < '0' || r[i] > '9' || i >= 4) { n = -1; break; }
            n = n * 10 + (r[i] - '0');
        }
        if (i == 0 || n < 10 || n > 1800) {
            say(fd, "park-rule door|closed|<10-1800 seconds>\n");
            return 2;
        }
    }
    x_mkdir(ROOTDIR "/settings", 0700);
    if (write_small(ROOTDIR "/settings/park_rule", r) < 0) { say(fd, "can't save it\n"); return 1; }
    logline("owner's parked rule:", r, -1, 0);
    say(fd, r);
    say(fd, "\n");
    return 0;
}

/* What a mod's own app may ask (its peer uid is the app of an enabled mod: g_mod). */
static int handle_mod(int fd, int argc, char **argv)
{
    const char *op = argv[0];
    if (seq(op, "whoami") && argc == 1) { say(fd, g_mod); say(fd, "\n"); return 0; }
    if (seq(op, "profile") && argc == 1) return op_profile(fd);
    if (seq(op, "setting-get") && (argc == 1 || (argc == 2 && seq(argv[1], g_mod)))) return op_setting_get(fd, g_mod);
    if (seq(op, "setting-set") && (argc == 2 || argc == 3)) return op_setting_set(fd, g_mod, argv[1], argc == 3 ? argv[2] : 0);
    if (seq(op, "setting") && argc >= 2 && argc <= 5) return op_setting(fd, argc, argv, g_mod);
    if (seq(op, "services") && argc == 1) return op_services(fd, g_mod);
    if ((seq(op, "service-restart") || seq(op, "service-stop") || seq(op, "service-start")) && argc == 2)
        return op_svc_ctl(fd, op + 8, g_mod, argv[1]);
    if (seq(op, "service-log") && argc == 2) return op_svc_log(fd, g_mod, argv[1]);
    if (seq(op, "usb") && argc == 1) return op_usb(fd, g_mod);
    if (seq(op, "vehicle") && argc >= 2) return op_vehicle(fd, g_mod, argc, argv);
    if (seq(op, "vehicle-do") && argc >= 2 && argc <= 5) return op_vehicle_do(fd, g_mod, argc, argv);
    if (seq(op, "wifi") && argc >= 2 && seq(argv[1], "projection")) {   /* only a mod with "wifi": {"projection": true} */
        static char asks[4096];
        char l[96];
        path3(l, sizeof l, "projection ", g_mod, "");
        if (read_small(ROOTDIR "/state/wifi.txt", asks, sizeof asks) > 0 && has_line(asks, l)) return op_wifi(fd, argc, argv);
    }
    say(fd, "not allowed for a mod's app\n");
    return 13;
}

static int handle(int fd, int whoami, int argc, char **argv)
{
    const char *op = argv[0];
    if (seq(op, "ping")) { say(fd, "ok\n"); return 0; }
    if (seq(op, "version")) { say(fd, "hmgapid " VERSION "\n"); return 0; }
    if (whoami == WHO_MOD) return handle_mod(fd, argc, argv);
    if (whoami == WHO_OTHER) { say(fd, "not allowed\n"); return 13; }
    if (seq(op, "profile") && argc == 1) return op_profile(fd);
    if (seq(op, "profile-event") && argc == 2 && (whoami == WHO_SYSTEM || whoami == WHO_ROOT)) return op_profile_event(fd, argv[1]);
    if (seq(op, "wifi") && argc >= 2 && seq(argv[1], "projection") && whoami == WHO_SYSTEM) return op_wifi(fd, argc, argv);   /* the CarPlay app runs as system */
    if (seq(op, "ap2") && argc == 2 && (whoami == WHO_SYSTEM || whoami == WHO_ROOT || whoami == WHO_APP)) return op_ap2(fd, argv[1], whoami);
    if (seq(op, "hotspot-key") && argc == 1 && (whoami == WHO_ROOT || whoami == WHO_APP)) return say_hotspot_key(fd);
    if (whoami == WHO_SYSTEM) { say(fd, "not allowed\n"); return 13; }

    if (seq(op, "mods") && argc == 1) return op_mods(fd);
    if (seq(op, "enable") && argc == 2) return op_toggle(fd, argv[1], 1);
    if (seq(op, "disable") && argc == 2) return op_toggle(fd, argv[1], 0);
    if (seq(op, "setting-get") && argc == 2) return op_setting_get(fd, argv[1]);
    if (seq(op, "mod-file") && argc == 3) return op_mod_file(fd, argv[1], argv[2]);
    if (seq(op, "setting-set") && (argc == 3 || argc == 4)) return op_setting_set(fd, argv[1], argv[2], argc == 4 ? argv[3] : 0);
    if (seq(op, "setting") && argc >= 2 && argc <= 5) return op_setting(fd, argc, argv, 0);
    if (seq(op, "log") && argc == 1) {   /* the log keeper's file (the end of it); logcat until it has one */
        char *a[] = { LOGCAT, "-d", "-v", "time", "-s", "HMG-API:V", 0 };
        sl k = x_open(ROOTDIR "/logs/hmgapi/log.log", O_RDONLY | O_CLOEXEC, 0);
        if (k >= 0) { x_close(k); return op_svc_log(fd, "hmgapi", "log"); }
        return run(fd, a);
    }
    if (seq(op, "engine") && argc >= 2) return op_engine(fd, argc, argv);
    if (seq(op, "services") && argc <= 2) return op_services(fd, argc == 2 ? argv[1] : 0);
    if ((seq(op, "service-restart") || seq(op, "service-stop") || seq(op, "service-start")) && argc == 3)
        return op_svc_ctl(fd, op + 8, argv[1], argv[2]);
    if (seq(op, "service-log") && argc == 3) return op_svc_log(fd, argv[1], argv[2]);
    if (seq(op, "usb") && argc <= 2) return op_usb(fd, argc == 2 ? argv[1] : 0);
    if (seq(op, "vehicle") && argc >= 2) return op_vehicle(fd, 0, argc, argv);
    if (seq(op, "vehicle-do") && argc >= 2 && argc <= 5) return op_vehicle_do(fd, 0, argc, argv);
    if (seq(op, "allow") && (argc == 2 || argc == 3)) return op_allow(fd, argc, argv);
    if (seq(op, "wifi") && argc >= 2 && (seq(argv[1], "iface") || seq(argv[1], "dhd") || seq(argv[1], "wl") || seq(argv[1], "ie"))) {   /* root and shell only */
        if (whoami != WHO_ROOT) { say(fd, "not allowed\n"); return 13; }
        return op_wifi_dev(fd, argc, argv);
    }
    if (seq(op, "wifi") && argc >= 2 && argc <= 4) return op_wifi(fd, argc, argv);
    if (seq(op, "park-rule") && argc <= 2) return op_park_rule(fd, argc, argv);
    if (seq(op, "micom-watch") && argc <= 9) return op_micom_watch(fd, argc, argv);
    if (seq(op, "micom-log") && argc == 1) return op_svc_log(fd, "hmgapi", "micom");
    if (seq(op, "reboot") && argc == 1) return op_reboot(fd, 0);
    if (seq(op, "reboot") && argc == 2 && seq(argv[1], "--gear-unknown-ok")) return op_reboot(fd, 1);
    if (whoami != WHO_ROOT) { say(fd, "not allowed\n"); return 13; }

    if (seq(op, "whoami") && argc == 1) { say(fd, g_mod[0] ? g_mod : "root"); say(fd, "\n"); return 0; }
    if (seq(op, "sh") && argc == 2) {
        char *a[] = { SH, "-c", argv[1], 0 };
        return run(fd, a);
    }
    if (seq(op, "remount") && argc == 2) return op_remount(fd, argv[1]);
    if (seq(op, "binds") && argc == 1) return op_binds(fd);
    say(fd, "unknown op or wrong arguments\n");
    return 2;
}

static char req[MAX_REQ + MAX_ARGS];

/* Requests that only read, answered: not in hmgapid.log. Keepers and mods poll them every few
 * seconds (home Wi-Fi's "vehicle parked"/"power"), which filled the log with nothing and wrote the
 * flash for it. A refusal or a failure is still logged. */
static int quiet_op(int argc, char **argv, int code)
{
    static const char *const reads[] = { "version", "whoami", "vehicle", "setting-get", "log", "service-log", "micom-log", 0 };
    const char *op = argv[0];
    int i;
    if (seq(op, "ping")) return 1;
    if (code != 0) return 0;
    for (i = 0; reads[i]; i++) if (seq(op, reads[i])) return 1;
    /* the home Wi-Fi keeper reads the driver's settings at every check (wifi dhd get, wifi wl get): only the
       changes and the failures are logged */
    if (seq(op, "wifi") && argc >= 3 && (seq(argv[1], "dhd") || seq(argv[1], "wl")) && seq(argv[2], "get")) return 1;
    if (seq(op, "wifi") && argc == 2 && seq(argv[1], "current")) return 1;   /* the app follows a connection with it */
    return 0;
}

static void serve(int fd)
{
    struct ucred cr;
    u32 len = sizeof cr, argc, i, used = 0;
    char magic[4], *argv[MAX_ARGS + 1];
    int code, whoami;
    x_alarm(REQ_TIMEOUT);   /* a client that doesn't send its request is dropped */
    if (x_getsockopt(fd, 1 /* SOL_SOCKET */, 17 /* SO_PEERCRED */, &cr, &len) < 0) return;
    if (rall(fd, magic, 4) || magic[0] != 'L' || magic[1] != 'F' || magic[2] != 'D' || magic[3] != '1') return;
    if (rall(fd, &argc, 4) || argc == 0 || argc > MAX_ARGS) return;
    for (i = 0; i < argc; i++) {
        u32 n;
        if (rall(fd, &n, 4) || n > MAX_ARG || used + n + 1 > sizeof req) return;
        if (n && rall(fd, req + used, n)) return;
        req[used + n] = 0;
        argv[i] = req + used;
        used += n + 1;
    }
    argv[argc] = 0;
    x_alarm(0);
    g_peer = cr.pid;
    whoami = who(cr.uid, cr.pid);
    code = handle(fd, whoami, (int)argc, argv);
    if (!quiet_op((int)argc, argv, code)) {   /* "<time> uid <n> (<who>) <op> -> <code>" */
        line_t l; l.n = 0; l.b[0] = 0;
        lnum(&l, cr.uid);
        lput(&l, whoami == WHO_ROOT ? " (root) " : whoami == WHO_APP ? " (app) " : whoami == WHO_SYSTEM ? " (system) " : " (other) ");
        lput(&l, argv[0]);
        lput(&l, " ->");
        logline("uid", l.b, code, 0);
    }
    done(fd, code);
}

/* ---------------- daemon ---------------- */
static int full_root(void)
{
    static char buf[2048];
    sl f = x_open("/proc/self/status", O_RDONLY | O_CLOEXEC, 0), n;
    const char *p;
    ul v = 0;
    if (f < 0) return 0;
    n = x_read(f, buf, sizeof buf - 1);
    x_close(f);
    if (n <= 0) return 0;
    buf[n] = 0;
    p = sstr(buf, "CapEff:");
    if (!p) return 0;
    p += 7;
    while (*p == '\t' || *p == ' ') p++;
    {   /* 16 hex digits; the low 32 bits (last 8) hold the capabilities checked */
        const char *q = p;
        while ((*q >= '0' && *q <= '9') || (*q >= 'a' && *q <= 'f')) q++;
        if (q - p > 8) p = q - 8;
        for (; p < q; p++) v = v * 16 + (ul)(*p <= '9' ? *p - '0' : *p - 'a' + 10);
    }
    return (v & 0x200003) == 0x200003;   /* CAP_SYS_ADMIN, CAP_DAC_OVERRIDE, CAP_CHOWN */
}

struct ksigaction { void *handler; ul flags; void *restorer; u32 mask[2]; };

static int daemon_main(void)
{
    struct sun a;
    int alen = sockaddr(&a), workers = 0;
    sl s, r;
    int ready[2];
#ifndef NOCAPCHECK
    if (!full_root()) {
        out(2, "hmgapid: not full root (started from adb?); start it from the boot hook\n");
        return 1;
    }
#endif
    x_umask(077);
    x_mkdir(ROOTDIR, 0700);
    /* earlier installs (NEMESIS daemon, umask 0) may have left these open to everyone */
    x_chmod(ROOTDIR, 0711);   /* traverse only: apps read public/ and mods' mod.json/hooks.jar */
    x_chmod(ROOTDIR "/mods", 0711);
    x_chmod(ROOTDIR "/settings", 0700);
    /* stock/system/bin/app_process: the zygote wrapper's fallback, run by every app_process caller
       (the shell user's am and pm too): traverse only, as the wrapper and the installer set it */
    x_chmod(ROOTDIR "/stock", 0711);
    x_chmod(ROOTDIR "/hook", 0700);
    x_mkdir(ROOTDIR "/state", 0700);
    x_unlink(ROOTDIR "/state/services.status");   /* nothing runs yet */
    x_unlink(ROOTDIR "/public/services.txt");
    s = x_socket(1, 1 | 02000000 /* SOCK_STREAM | SOCK_CLOEXEC */, 0);
    if (s < 0) return 1;
    r = x_bind(s, &a, alen);
    if (r == -EADDRINUSE) { out(1, "hmgapid: already running\n"); return 0; }
    if (r < 0 || x_listen(s, 16) < 0) { out(2, "hmgapid: can't listen\n"); return 1; }

    /* detach: the boot hook's process may be killed when it returns */
    if (x_pipe(ready) < 0) return 1;
    r = x_fork();
    if (r < 0) return 1;
    if (r > 0) {   /* wait until the daemon is up, then return to the boot hook */
        char c;
        sl child = r, got;
        x_close(ready[1]);
        x_close(s);
        got = x_read(ready[0], &c, 1);
        x_wait4(child, 0, 0);
        out(1, got == 1 ? "hmgapid: started\n" : "hmgapid: start failed\n");
        return got == 1 ? 0 : 1;
    }
    x_setsid();
    r = x_fork();
    if (r != 0) x_exit(r < 0 ? 1 : 0);
    {
        struct ksigaction ign;
        sl nul = x_open("/dev/null", O_RDWR, 0);
        mset(&ign, 0, sizeof ign);
        ign.handler = (void *)1;   /* SIG_IGN: a client that hangs up mustn't kill us */
        x_sigaction(SIGPIPE, &ign, 0);
        if (nul >= 0) { x_dup2(nul, 0); x_dup2(nul, 1); x_dup2(nul, 2); if (nul > 2) x_close(nul); }
    }
    logline("hmgapid " VERSION " started, pid", 0, x_getpid(), 0);
    x_write(ready[1], "1", 1);
    x_close(ready[1]);
    x_close(ready[0]);

    for (;;) {
        static struct { int fd; short ev, rev; } p[MAX_SVC + 1];
        static int of[MAX_SVC + 1];
        int np = 1, i;
        sl c;
        for (;;) {   /* children: services and op workers */
            int st = 0;
            sl k = x_wait4(-1, &st, WNOHANG);
            if (k <= 0) break;
            if (!svc_exited(k, st, x_time()) && workers > 0) workers--;
        }
        svc_tick();
        /* the socket, and every service's output pipe */
        p[0].fd = (int)s; p[0].ev = POLLIN; p[0].rev = 0;
        for (i = 0; i < nsvc; i++) {
            if (svcs[i].outfd < 0) continue;
            p[np].fd = svcs[i].outfd; p[np].ev = POLLIN; p[np].rev = 0;
            of[np++] = i;
        }
        if (x_poll(p, np, 1000) <= 0) continue;
        for (i = 1; i < np; i++) if (p[i].rev) svc_read(&svcs[of[i]], x_time());
        if (!(p[0].rev & POLLIN)) continue;
        c = x_accept(s);
        if (c < 0) continue;
        if (workers >= MAX_WORKERS) { done((int)c, 75); x_close(c); continue; }   /* busy */
        r = x_fork();
        if (r == 0) {
            x_close(s);
            serve((int)c);
            x_exit(0);
        }
        if (r > 0) workers++;
        x_close(c);
    }
}

/* The boot hook's one line (install-recovery.sh, qb_runtime.sh) and HMG-API's NEMESIS
 * service. It returns at once, so the boot script goes straight on to NEMESIS's start:
 * waiting on HMG-API's boot steps held it (two minutes in 1.0.0). A detached child (own
 * session, none of the caller's fds: init's oneshot cleanup can't take it down, and it
 * holds none of the script's pipes) starts the daemon if none runs (the zygote wrapper
 * usually started it already), then runs boot.sh if it's the first this boot: BOOTMARK,
 * made with O_EXCL on tmpfs, is the once-per-boot lock, so the other triggers stop there. */
static int boot_main(void)
{
    static char *a[] = { SH, ROOTDIR "/boot.sh", 0 };
    sl r, f;
    int i;
#ifndef NOCAPCHECK
    if (!full_root()) {
        out(2, "hmgapid: not full root (started from adb?); start it from the boot hook\n");
        return 1;
    }
#endif
    r = x_fork();
    if (r < 0) return 1;
    if (r > 0) {   /* the middle child exits at once; the grandchild is init's */
        while (x_wait4(r, 0, 0) == -EINTR) ;
        return 0;
    }
    x_setsid();
    if (x_fork() != 0) x_exit(0);
    f = x_open("/dev/null", O_RDWR, 0);
    if (f >= 0) { x_dup2(f, 0); x_dup2(f, 1); x_dup2(f, 2); }
    for (i = 3; i < 1024; i++) x_close(i);
    if (daemon_main() != 0) x_exit(0);
    f = x_open(BOOTMARK, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
    if (f < 0) x_exit(0);   /* another trigger ran boot.sh this boot */
    x_close(f);
    f = x_open(ROOTDIR "/boot.log", O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (f >= 0) { x_dup2(f, 1); x_dup2(f, 2); if (f > 2) x_close(f); }
    logline("boot: running boot.sh", 0, -1, 0);
    x_execve(a[0], a, g_env);
    logline("boot: can't run boot.sh", 0, -1, 0);
    x_exit(127);
}

/* ---------------- client ---------------- */
static int client(int argc, char **argv)
{
    struct sun a;
    int alen = sockaddr(&a);
    sl s = x_socket(1, 1 | 02000000, 0), r;
    u32 n = (u32)argc, i;
    static char buf[65536];
    if (s < 0) return 1;
    r = x_connect(s, &a, alen);
    if (r < 0) {
        out(2, r == -ECONNREFUSED || r == -ENOENT || r == -111 ? "hmgapid: not running\n" : "hmgapid: can't connect\n");
        return 1;
    }
    if (wall((int)s, "LFD1", 4) || wall((int)s, &n, 4)) return 1;
    for (i = 0; i < n; i++) {
        u32 k = (u32)slen(argv[i]);
        if (wall((int)s, &k, 4) || wall((int)s, argv[i], k)) return 1;
    }
    for (;;) {
        u8 h[5];
        u32 k;
        if (rall((int)s, h, 5)) { out(2, "hmgapid: connection lost\n"); return 1; }
        k = (u32)h[1] | ((u32)h[2] << 8) | ((u32)h[3] << 16) | ((u32)h[4] << 24);
        if (h[0] == 'X') {
            u32 code = 0;
            if (k != 4 || rall((int)s, &code, 4)) return 1;
            return (int)code;
        }
        while (k) {
            u32 m = k > sizeof buf ? sizeof buf : k;
            if (rall((int)s, buf, m)) return 1;
            wall(1, buf, m);
            k -= m;
        }
    }
}

/* ---------------- home Wi-Fi's helper (run locally, not through the daemon) ----------------
 * hmgapid wpa <ctrl socket> <cmd>  one wpa_supplicant (or hostapd) control command, its answer on stdout
 * hmgapid wpa <ctrl socket> -      the command from stdin (its first line): one with a network's key in it, which must
 *                                  not be in an argument (every process can read those)
 * Used by HMG-API's home Wi-Fi keeper (state/wifi.sh). */
#define x_send(fd, b, n) S4(289, fd, b, n, 0)
#define x_recv(fd, b, n) S4(291, fd, b, n, 0)

static u8 nlbuf[8192] __attribute__((aligned(4)));

static int wpa_ctl(int argc, char **argv)
{
    struct { unsigned short fam; char path[108]; } to, me;
    struct { int fd; short ev, rev; } pf;
    int fd, i, r;
    sl n, pid = x_getpid();
    static char in[512];
    const char *cmd;
    if (argc != 4 || slen(argv[2]) >= sizeof to.path) { out(2, "usage: hmgapid wpa <ctrl socket> <command, or - for stdin>\n"); return 2; }
    cmd = argv[3];
    if (seq(cmd, "-")) {
        ul got = 0, j;
        while (got < sizeof in - 1 && (n = x_read(0, in + got, sizeof in - 1 - got)) != 0) {
            if (n == -EINTR) continue;
            if (n < 0) break;
            got += (ul)n;
        }
        if (got == sizeof in - 1) { out(2, "hmgapid: wpa: that command is too long\n"); return 2; }
        for (j = 0; j < got && in[j] != '\n'; j++) ;
        in[j] = 0;
        cmd = in;
    }
    mset(&to, 0, sizeof to); mset(&me, 0, sizeof me);
    to.fam = me.fam = 1;   /* AF_UNIX */
    mcpy(to.path, argv[2], slen(argv[2]));
    /* an abstract address for the answer: wpa_supplicant (user wifi) can always send to it */
    mcpy(me.path + 1, "hmgapi-wpa-", 11);
    for (i = 0; i < 8; i++) me.path[12 + i] = "0123456789abcdef"[(pid >> (28 - 4 * i)) & 15];
    fd = (int)x_socket(1, 2, 0);   /* AF_UNIX, SOCK_DGRAM */
    if (fd < 0 || x_bind(fd, &me, 2 + 20) < 0) { out(2, "hmgapid: wpa: no socket\n"); return 1; }
    if (x_connect(fd, &to, sizeof to) < 0) { out(2, "hmgapid: wpa: wpa_supplicant isn't answering\n"); x_close(fd); return 1; }
    if (x_send(fd, cmd, slen(cmd)) < 0) { out(2, "hmgapid: wpa: send failed\n"); x_close(fd); return 1; }
    for (;;) {
        pf.fd = fd; pf.ev = POLLIN; pf.rev = 0;
        r = (int)x_poll(&pf, 1, 10000);
        if (r == -EINTR) continue;
        if (r <= 0) { out(2, "hmgapid: wpa: no answer\n"); x_close(fd); return 1; }
        n = x_recv(fd, nlbuf, sizeof nlbuf - 1);
        if (n <= 0) { x_close(fd); return 1; }
        if (nlbuf[0] == '<') continue;   /* an unsolicited event ("<3>CTRL-EVENT-..."), not the answer */
        wall(1, nlbuf, (ul)n);
        if (nlbuf[n - 1] != '\n') out(1, "\n");
        x_close(fd);
        return 0;
    }
}

int main(int argc, char **argv, char **envp)
{
    g_env = envp;
    if (argc < 2) {
        out(2, "usage: hmgapid daemon | hmgapid boot | hmgapid <op> [args...]\n"
               "ops: ping, version, mods, enable <id>, disable <id>, setting-get <id>,\n"
               "     setting-set <id> <json> [<profile>], setting list [<id>] [--json]|get <id> <key>|set <id> <key> <value>|reset <id> <key>,\n"
               "     mod-file <id> mod.json|settings.json, log, reboot [--gear-unknown-ok], engine <plan|apply|keep|restore|status|recover|safe [on|off]>,\n"
               "     services [mod], service-restart|service-stop|service-start <mod> <name>, service-log <mod> <name>,\n"
               "     usb [mod], profile, profile-event 0|1|2|guest-off|guest-to-1, sh <command>, remount rw|ro, binds\n"
               "a mod's own app: whoami, profile, setting-get, setting-set <json> [<profile>], setting ... (its own), services, service-restart|stop|start <name>,\n"
               "     service-log <name>, usb\n");
        return 2;
    }
    if (seq(argv[1], "daemon")) return daemon_main();
    if (seq(argv[1], "boot") && argc == 2) return boot_main();
    if (seq(argv[1], "wpa")) return wpa_ctl(argc, argv);
    return client(argc - 1, argv + 1);
}

__attribute__((naked, noreturn)) void _start(void)
{
    asm volatile("ldr r0,[sp]\n add r1,sp,#4\n add r2,r1,r0,lsl #2\n add r2,r2,#4\n"
                 "bl main\n mov r7,#248\n svc 0\n");
}
