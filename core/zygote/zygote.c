/*
 * hmgapi-hook zygote wrapper: installed as /system/bin/app_process, runs the
 * stock binary (kept as app_process.hmgapi-stock) with the same arguments.
 *
 * For the zygote only (argv has --zygote), it adds LD_PRELOAD=libhmgapi_hook.so
 * when all of these hold, so the hook runtime loads into every app:
 *   /data/hmgapi/hook/enable exists      (step 2 creates it)
 *   /data/hmgapi/hook/disable is absent  (manual off switch)
 *   /system/lib/libhmgapi_hook.so exists
 *   boot guard: fewer than MAXSTARTS (3) earlier starts in this kernel boot, and
 *   fewer than MAXBOOTS (6) in a row overall, that didn't last GUARD_DELAY
 * Boot guard: /data/hmgapi/hook/starts counts the starts in a row that didn't last,
 * across restarts; /data/hmgapi/hook/boot holds the kernel's boot_id and the count
 * within that boot. A crash loop from a hook happens within one boot (on 4.4 a
 * system_server crash kills the zygote and init starts it again), so 3 there turn
 * the hooks off. A head unit restarted or switched off within GUARD_DELAY of
 * starting (installs, applies, the car turned off) is a new boot: those count
 * only toward MAXBOOTS, which still stops a loop of full restarts. With no
 * boot_id, every start counts as the same boot (MAXSTARTS overall, as before).
 * Reset: with hooks on, a watcher (double-forked, so init adopts it and the
 * zygote never sees it exit) waits GUARD_DELAY seconds and, if this zygote pid is
 * still alive, writes 0 to starts and removes boot: the start worked.
 * Stock ARM app_process re-execs /system/bin/app_process once with
 * NO_ADDR_COMPAT_LAYOUT_FIXUP=1 (ADDR_COMPAT_LAYOUT personality), so the zygote
 * passes through here twice per start. Only the first pass counts and sets the
 * preload; the second passes the environment through (LD_PRELOAD included).
 * hmgapid: every zygote start (first pass, hooks on or off) also starts
 * /system/bin/hmgapid daemon, double-forked, so the root daemon runs even when a
 * boot script lost HMG-API's hook (reinstalling NEMESIS rewrites
 * install-recovery.sh). hmgapid is single-instance (its socket bind): a second
 * start, here or from the boot hook, just exits.
 * Every start writes one line to the kernel log (tag "hmgapi-hook").
 * Fallback: if the stock copy is gone, won't run, or is itself a wrapper or NEMESIS
 * LivePatch's script (both would only come back here: #397, #400), this runs the
 * install's stock backup (/data/hmgapi/stock/system/bin/app_process) under the same
 * check, so Android still starts and HMG-API's repair can run from there. Every
 * app_process caller then runs the backup, not only the root zygote (the shell user's
 * am and pm are app_process too), so before running it this opens its last BAKDIRS
 * folders to traversal (0711: anyone may reach the file, nobody but root may list or
 * change them) and the file to 0755, the modes /system gives it.
 * USB rescue: if neither runs, a USB stick (FAT32, exFAT or NTFS) with HMGAPI-RESCUE/app_process whose
 * md5 is a known stock build (STOCKSUMS, built in from install/common/stock.txt: a
 * stick can't add to it) becomes the backup and runs. Init starts the zygote again
 * every few seconds, so a stick plugged in at any time is found at the next start;
 * the first such start in a boot also sets sys.boot.vbus=on (system_server's job,
 * which powers the port). Nothing here writes /system. If nothing runs there is
 * nothing left, so this file stays as small as possible.
 *
 * Builds freestanding for ARM (no libc, raw syscalls). AGPL-3.0-or-later.
 */
typedef unsigned long ul;

#ifndef STOCK
#define STOCK "/system/bin/app_process.hmgapi-stock"
#endif
#ifndef STOCKBAK
#define STOCKBAK "/data/hmgapi/stock/system/bin/app_process"
#endif
#ifndef STOCKSUMS
#define STOCKSUMS ""   /* build.sh: the md5s in install/common/stock.txt, comma-separated */
#endif
#ifndef BAKDIRS
#define BAKDIRS 3   /* stock, system and bin under /data/hmgapi (itself 0711 since install) */
#endif
#ifndef USBMNT
#define USBMNT "/dev/.hmgapi-usb"
#endif
#ifndef USBFILE
#define USBFILE "HMGAPI-RESCUE/app_process"
#endif
#ifndef VBUSMARK
#define VBUSMARK "/dev/.hmgapi-vbus"
#endif
#ifndef KMSG
#define KMSG "/dev/kmsg"
#endif
#ifndef HOOKDIR
#define HOOKDIR "/data/hmgapi/hook"
#endif
#ifndef HOOKLIB
#define HOOKLIB "/system/lib/libhmgapi_hook.so"
#endif
#ifndef HMGAPID
#define HMGAPID "/system/bin/hmgapid"
#endif
#ifndef BOOTID
#define BOOTID "/proc/sys/kernel/random/boot_id"
#endif
#define MAXSTARTS 3   /* in one kernel boot */
#define MAXBOOTS 6    /* in a row, across restarts */
#ifndef GUARD_DELAY
#define GUARD_DELAY 120
#endif
#define MAXENV 256

static long sys3(long n, long a, long b, long c)
{
    register long r7 asm("r7") = n; register long r0 asm("r0") = a;
    register long r1 asm("r1") = b; register long r2 asm("r2") = c;
    asm volatile("svc 0" : "+r"(r0) : "r"(r7), "r"(r1), "r"(r2) : "memory");
    return r0;
}
static long sys5(long n, long a, long b, long c, long d, long e)
{
    register long r7 asm("r7") = n; register long r0 asm("r0") = a;
    register long r1 asm("r1") = b; register long r2 asm("r2") = c;
    register long r3 asm("r3") = d; register long r4 asm("r4") = e;
    asm volatile("svc 0" : "+r"(r0) : "r"(r7), "r"(r1), "r"(r2), "r"(r3), "r"(r4) : "memory");
    return r0;
}
static long xopen(const char *p, int fl, int m) { return sys3(5, (long)p, fl, m); }
static long xread(int fd, void *b, ul n) { return sys3(3, fd, (long)b, n); }
static long xwrite(int fd, const void *b, ul n) { return sys3(4, fd, (long)b, n); }
static void xclose(int fd) { sys3(6, fd, 0, 0); }
static long xexecve(const char *p, char **av, char **ev) { return sys3(11, (long)p, (long)av, (long)ev); }
static long xfork(void) { return sys3(2, 0, 0, 0); }
static long xgetpid(void) { return sys3(20, 0, 0, 0); }
static void xexit(int c) { sys3(1, c, 0, 0); for (;;) ; }
static void xsleep(long s) { long ts[2] = { s, 0 }; sys3(162, (long)ts, 0, 0); }
static void xunlink(const char *p) { sys3(10, (long)p, 0, 0); }
#define O_RDONLY 0
#define O_WRONLY 1
#define O_WR 0x241   /* O_WRONLY|O_CREAT|O_TRUNC */
#define O_APPEND 0x400
#define O_EXCLNEW 0xc1   /* O_WRONLY|O_CREAT|O_EXCL */
/* EABI numbers (CLAUDE.md: never OABI-only ones) */
static void xmkdir(const char *p, int m) { sys3(39, (long)p, m, 0); }
static void xchmod(const char *p, int m) { sys3(15, (long)p, m, 0); }
static long xrename(const char *a, const char *b) { return sys3(38, (long)a, (long)b, 0); }
static long xfsync(int fd) { return sys3(118, fd, 0, 0); }
static long xmount(const char *dev, const char *dir, const char *type, ul fl)
{ return sys5(21, (long)dev, (long)dir, (long)type, fl, 0); }
static void xumount(const char *dir) { sys3(52, (long)dir, 0, 0); }   /* umount2(dir, 0) */
#define MS_RDONLY 1
#define MS_NOSUID 2
#define MS_NODEV 4
#define MS_NOEXEC 8

static int seq(const char *a, const char *b) { while (*a && *a == *b) a++, b++; return *a == *b; }
static int spre(const char *s, const char *p) { while (*p && *s == *p) s++, p++; return !*p; }
static int exists(const char *p) { long fd = xopen(p, O_RDONLY, 0); if (fd < 0) return 0; xclose(fd); return 1; }

static char line[256];
static ul lpos;
static void put(const char *s) { while (*s && lpos < sizeof line - 2) line[lpos++] = *s++; }
static void putn(long v)
{
    char t[12]; int i = 0;
    if (v < 0) { put("-"); v = -v; }
    do t[i++] = '0' + v % 10; while ((v /= 10) && i < 11);
    while (i) { char c[2] = { t[--i], 0 }; put(c); }
}
static void flush(void)
{
    long fd = xopen(KMSG, O_WRONLY | O_APPEND, 0);
    line[lpos++] = '\n';
    if (fd >= 0) { xwrite(fd, line, lpos); xclose(fd); }
    lpos = 0;
}

/* the number at the start of a file, or 0 (absent, empty, not a number) */
static long readnum(const char *path, char *buf, ul size, long *len)
{
    long fd = xopen(path, O_RDONLY, 0), n = 0, v = 0, i;
    if (fd >= 0) {
        n = xread(fd, buf, size);
        xclose(fd);
        if (n < 0) n = 0;
    }
    if (len) *len = n;
    for (i = 0; i < n && buf[i] >= '0' && buf[i] <= '9'; i++) v = v * 10 + (buf[i] - '0');
    return v;
}
static void putnum(char *t, int *k, long v)
{
    char d[12]; int i = 0;
    do d[i++] = '0' + v % 10; while ((v /= 10) && i < 11);
    while (i) t[(*k)++] = d[--i];
}

/* Bumps both counters (in a row: starts; this boot: boot). Returns the in-a-row count
   before this start, or -1 when it can't be written; *inboot gets this boot's count
   before this start (the in-a-row one when there's no boot_id). */
static long bump_starts(long *inboot)
{
    static char b[16], id[48], saved[96];
    long fd, v, idn = 0, sn = 0, i, k;
    int same, w;
    v = readnum(HOOKDIR "/starts", b, sizeof b, 0);
    fd = xopen(BOOTID, O_RDONLY, 0);
    if (fd >= 0) {
        idn = xread(fd, id, sizeof id - 1);
        xclose(fd);
        if (idn < 0) idn = 0;
        while (idn > 0 && (id[idn - 1] == '\n' || id[idn - 1] == ' ')) idn--;
    }
    fd = xopen(HOOKDIR "/boot", O_RDONLY, 0);
    if (fd >= 0) {
        sn = xread(fd, saved, sizeof saved - 1);
        xclose(fd);
        if (sn < 0) sn = 0;
    }
    saved[sn] = 0;
    /* hook/boot: "<boot_id> <count>" */
    same = idn > 0 && sn > idn && saved[idn] == ' ';
    for (i = 0; same && i < idn; i++) if (saved[i] != id[i]) same = 0;
    if (idn == 0) *inboot = v;
    else if (same) { *inboot = 0; for (k = idn + 1; k < sn && saved[k] >= '0' && saved[k] <= '9'; k++) *inboot = *inboot * 10 + (saved[k] - '0'); }
    else *inboot = 0;
    fd = xopen(HOOKDIR "/starts", O_WR, 0600);
    if (fd < 0) return -1;
    { char t[12]; int n = 0; putnum(t, &n, v + 1); xwrite(fd, t, n); }
    xclose(fd);
    if (idn > 0) {
        fd = xopen(HOOKDIR "/boot", O_WR, 0600);
        if (fd >= 0) {
            w = 0;
            for (i = 0; i < idn && w < (int)sizeof saved - 14; i++) saved[w++] = id[i];
            saved[w++] = ' ';
            putnum(saved, &w, *inboot + 1);
            saved[w++] = '\n';
            xwrite(fd, saved, w);
            xclose(fd);
        }
    }
    return v;
}
static int alive(long pid)
{
    char p[24] = "/proc/", c;
    int i = 6, k = 0; char t[12]; long fd, n;
    do t[k++] = '0' + pid % 10; while ((pid /= 10) && k < 11);
    while (k) p[i++] = t[--k];
    p[i] = 0;
    { const char *s = "/cmdline"; while (*s) p[i++] = *s++; p[i] = 0; }
    fd = xopen(p, O_RDONLY, 0);
    if (fd < 0) return 0;
    n = xread(fd, &c, 1);     /* a zombie has an empty cmdline */
    xclose(fd);
    return n == 1;
}

/* Double fork: the middle child exits at once and is reaped here, before the
   exec, so the zygote never gets a SIGCHLD for it. */
static void start_watcher(void)
{
    long zpid = xgetpid(), pid = xfork();
    if (pid == 0) {
        if (xfork() == 0) {
            long fd;
            sys3(66, 0, 0, 0);                 /* setsid */
            xsleep(GUARD_DELAY);
            if (!alive(zpid)) xexit(0);
            fd = xopen(HOOKDIR "/starts", O_WR, 0600);
            if (fd >= 0) { xwrite(fd, "0", 1); xclose(fd); }
            xunlink(HOOKDIR "/boot");
            put("<6>hmgapi-hook: zygote "); putn(zpid); put(" up "); putn(GUARD_DELAY);
            put(" s, boot guard reset"); flush();
        }
        xexit(0);
    }
    if (pid > 0) sys3(114, pid, 0, 0);         /* wait4(pid, NULL, 0, NULL) */
}

/* hmgapid daemon, double-forked like the watcher (it detaches by itself too) */
static void start_hmgapid(char **ev)
{
    long pid = xfork();
    if (pid == 0) {
        if (xfork() == 0) {
            static char *av[] = { HMGAPID, "daemon", 0 };
            sys3(66, 0, 0, 0);                 /* setsid */
            xexecve(HMGAPID, av, ev);
        }
        xexit(0);
    }
    if (pid > 0) sys3(114, pid, 0, 0);
}

/* 1 if the file would only run this wrapper again: an HMG-API wrapper (every version
   names app_process.hmgapi-stock) or NEMESIS LivePatch's script (it runs .real, which
   is this wrapper under NEMESIS 1.17). Unreadable files return 0: the exec decides.
   Each pattern is two strings matched back to back, so this binary never holds the
   LivePatch marker in one piece: NEMESIS's watchdog and our installers recognise its
   script by that text, and must never take this wrapper for it. */
static long at(const char *b, long i, long n, const char *s)   /* length of s if b[i..] starts with it, else -1 */
{
    long j;
    for (j = 0; s[j]; j++) if (i + j >= n || b[i + j] != s[j]) return -1;
    return j;
}
static int loops_back(const char *path)
{
    static const char *pat[][2] = { { "app_process.hmgapi-stock", "" }, { "# NEMESIS", " LivePatch" } };
    static char b[4096 + 32];
    long fd = xopen(path, O_RDONLY, 0), n, keep = 0, i, k, l;
    if (fd < 0) return 0;
    while ((n = xread(fd, b + keep, 4096)) > 0) {
        n += keep;
        for (k = 0; k < 2; k++)
            for (i = 0; i < n; i++)
                if ((l = at(b, i, n, pat[k][0])) >= 0 && at(b, i + l, n, pat[k][1]) >= 0) { xclose(fd); return 1; }
        keep = n < 31 ? n : 31;            /* a match across two reads */
        for (i = 0; i < keep; i++) b[i] = b[n - keep + i];
    }
    xclose(fd);
    return 0;
}

/* exec path unless it loops back; returns only when it didn't run (logs why) */
static void try_exec(const char *path, char **argv, char **env)
{
    long rc;
    if (loops_back(path)) {
        put("<3>hmgapi-hook: "); put(path); put(" is a wrapper or LivePatch script, not stock: not running it");
        flush();
        return;
    }
    rc = xexecve(path, argv, env);
    put("<3>hmgapi-hook: exec "); put(path); put(" failed, errno "); putn(-rc);
    flush();
}

/* MD5 (RFC 1321), for the USB rescue's stock check only */
static const unsigned MK[64] = {
    0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
    0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
    0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
    0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
    0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
    0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
    0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
    0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391 };
static const unsigned char MR[16] = { 7, 12, 17, 22, 5, 9, 14, 20, 4, 11, 16, 23, 6, 10, 15, 21 };
static void md5blk(unsigned *h, const unsigned char *p)
{
    unsigned w[16], a = h[0], b = h[1], c = h[2], d = h[3], f, t;
    int i, g;
    for (i = 0; i < 16; i++) w[i] = p[4 * i] | p[4 * i + 1] << 8 | p[4 * i + 2] << 16 | (unsigned)p[4 * i + 3] << 24;
    for (i = 0; i < 64; i++) {
        if (i < 16) { f = (b & c) | (~b & d); g = i; }
        else if (i < 32) { f = (d & b) | (~d & c); g = (5 * i + 1) & 15; }
        else if (i < 48) { f = b ^ c ^ d; g = (3 * i + 5) & 15; }
        else { f = c ^ (b | ~d); g = (7 * i) & 15; }
        t = d; d = c; c = b;
        f += a + MK[i] + w[g];
        b += f << MR[(i >> 4) * 4 + (i & 3)] | f >> (32 - MR[(i >> 4) * 4 + (i & 3)]);
        a = t;
    }
    h[0] += a; h[1] += b; h[2] += c; h[3] += d;
}
static void md5hex(const unsigned char *m, ul n, char *hex)   /* hex: 33 bytes */
{
    unsigned h[4] = { 0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476 };
    unsigned char t[128];
    ul i, r = n & 63, tl = r < 56 ? 64 : 128;
    for (i = 0; i + 64 <= n; i += 64) md5blk(h, m + i);
    for (i = 0; i < tl; i++) t[i] = i < r ? m[n - r + i] : i == r ? 0x80 : 0;
    for (i = 0; i < 4; i++) { t[tl - 8 + i] = (unsigned char)((n << 3) >> (8 * i)); t[tl - 4 + i] = (unsigned char)((n >> 29) >> (8 * i)); }
    md5blk(h, t); if (tl == 128) md5blk(h, t + 64);
    for (i = 0; i < 16; i++) {
        unsigned char v = (unsigned char)(h[i / 4] >> (8 * (i % 4)));
        hex[2 * i] = "0123456789abcdef"[v >> 4]; hex[2 * i + 1] = "0123456789abcdef"[v & 15];
    }
    hex[32] = 0;
}
static int known_stock(const char *hex)
{
    const char *s = STOCKSUMS;
    int j;
    while (*s) {
        for (j = 0; j < 32 && s[j] == hex[j]; j++) ;
        if (j == 32 && (s[32] == ',' || !s[32])) return 1;
        while (*s && *s != ',') s++;
        if (*s) s++;
    }
    return 0;
}

/* sys.boot.vbus=on through init's property socket. prop_msg is cmd, name[32], value[128]: 164 bytes;
   HKMC raised AOSP's value[92] (stock libc __system_property_set; init refuses any other size) */
static void set_vbus(void)
{
    static struct { unsigned cmd; char name[32]; char value[128]; } m;
    static const char n[] = "sys.boot.vbus", v[] = "on", sock[] = "/dev/socket/property_service";
    struct { unsigned short fam; char path[108]; } a;
    long fd;
    ul i;
    if (exists(VBUSMARK)) return;                     /* once per boot (/dev is tmpfs), once it went through */
    m.cmd = 1;
    for (i = 0; i < sizeof n; i++) m.name[i] = n[i];
    for (i = 0; i < sizeof v; i++) m.value[i] = v[i];
    a.fam = 1;                                        /* AF_UNIX */
    for (i = 0; i < sizeof sock; i++) a.path[i] = sock[i];
    fd = sys3(281, 1, 1, 0);                          /* socket(AF_UNIX, SOCK_STREAM, 0) */
    if (fd < 0) return;
    if (sys3(283, fd, (long)&a, 2 + sizeof sock) == 0 && xwrite(fd, &m, sizeof m) == (long)sizeof m) {
        long mk = xopen(VBUSMARK, O_EXCLNEW, 0600);
        if (mk >= 0) xclose(mk);
        put("<5>hmgapi-hook: sys.boot.vbus=on (USB port power)"); flush();
    }
    xclose(fd);
}

/* A known stock app_process from a USB stick becomes the backup (STOCKBAK). 1 if it did. */
static unsigned char ubuf[65536];
static int usb_rescue(void)
{
    static const char *dev[] = { "/dev/block/sda1", "/dev/block/sda", "/dev/block/sdb1", "/dev/block/sdb",
                                 "/dev/block/sdc1", "/dev/block/sdc", "/dev/block/sdd1", "/dev/block/sdd" };
    static char path[sizeof USBMNT + sizeof USBFILE + 1], hex[33], hex2[33];
    long fd, n = 0, r, k;
    ul i, j;
    int found = 0, d;
    for (i = 0, j = 0; USBMNT[j]; j++) path[i++] = USBMNT[j];
    path[i++] = '/';
    for (j = 0; USBFILE[j]; j++) path[i++] = USBFILE[j];
    path[i] = 0;
#ifndef USBTEST
    set_vbus();
    xmkdir(USBMNT, 0700);
#endif
    for (d = 0; d < (int)(sizeof dev / sizeof *dev) && !found; d++) {
#ifndef USBTEST
        if (!exists(dev[d])) continue;
        {   /* FAT, then the Tuxera exFAT and NTFS drivers init loads (texfat.ko, tntfs.ko) */
            static const char *fs[] = { "vfat", "texfat", "tntfs" };
            int f;
            for (f = 0; f < 3; f++)
                if (xmount(dev[d], USBMNT, fs[f], MS_RDONLY | MS_NOSUID | MS_NODEV | MS_NOEXEC) == 0) break;
            if (f == 3) continue;
        }
#else
        if (d) break;
#endif
        fd = xopen(path, O_RDONLY, 0);
        if (fd >= 0) {
            n = 0;
            while (n < (long)sizeof ubuf && (r = xread(fd, ubuf + n, sizeof ubuf - n)) > 0) n += r;
            xclose(fd);
            md5hex(ubuf, n, hex);
            put("<5>hmgapi-hook: USB "); put(dev[d]); put(": " USBFILE " md5 "); put(hex);
            if (n >= (long)sizeof ubuf || !known_stock(hex)) { put(", not a known stock build: not used"); n = 0; }
            else { put(", known stock"); found = 1; }
            flush();
        }
#ifndef USBTEST
        xumount(USBMNT);
#endif
    }
    if (!found) return 0;
    /* the backup's folders (0711: see bak_modes), then write, fsync, rename, read back */
    {
        static char dir[sizeof STOCKBAK + 8], tmp[sizeof STOCKBAK + 8];
        for (i = 0; STOCKBAK[i]; i++) {
            dir[i] = STOCKBAK[i];
            if (STOCKBAK[i] == '/' && i) { dir[i] = 0; xmkdir(dir, 0711); dir[i] = '/'; }
        }
        for (i = 0; STOCKBAK[i]; i++) tmp[i] = STOCKBAK[i];
        for (j = 0; ".usb"[j]; j++) tmp[i++] = ".usb"[j];
        tmp[i] = 0;
        fd = xopen(tmp, O_WR, 0755);
        if (fd < 0) { put("<3>hmgapi-hook: can't write " STOCKBAK); flush(); return 0; }
        k = xwrite(fd, ubuf, n);
        if (k != n || xfsync(fd) < 0) { xclose(fd); xunlink(tmp); put("<3>hmgapi-hook: writing " STOCKBAK " failed"); flush(); return 0; }
        xclose(fd);
        if (xrename(tmp, STOCKBAK) < 0) { xunlink(tmp); put("<3>hmgapi-hook: rename onto " STOCKBAK " failed"); flush(); return 0; }
        fd = xopen(STOCKBAK, O_RDONLY, 0);
        k = 0;
        if (fd >= 0) { while (k < (long)sizeof ubuf && (r = xread(fd, ubuf + k, sizeof ubuf - k)) > 0) k += r; xclose(fd); }
        md5hex(ubuf, k, hex2);
        for (j = 0; j < 32 && hex[j] == hex2[j]; j++) ;
        if (k != n || j != 32) { put("<3>hmgapi-hook: " STOCKBAK " reads back wrong"); flush(); return 0; }
        put("<5>hmgapi-hook: stock app_process from USB is now " STOCKBAK); flush();
    }
    return 1;
}

/* the backup runnable by any caller: its last BAKDIRS folders 0711, the file 0755. Only root
 * can change them (the zygote's first start does); for anyone else these calls just fail */
static void bak_modes(void)
{
    static char dir[sizeof STOCKBAK];
    int i, n = 0;
    for (i = 0; STOCKBAK[i]; i++) dir[i] = STOCKBAK[i];
    dir[i] = 0;
    xchmod(dir, 0755);
    for (i--; i > 0 && n < BAKDIRS; i--)
        if (dir[i] == '/') { dir[i] = 0; xchmod(dir, 0711); n++; }
}

static char *env[MAXENV];
static char preload[] = "LD_PRELOAD=" HOOKLIB;

int main(int argc, char **argv, char **envp)
{
    int i, n = 0, zygote = 0, use = 0, reexec = 0;
    long starts = -1, inboot = 0;

    for (i = 1; i < argc; i++)
        if (seq(argv[i], "--zygote")) zygote = 1;
    for (i = 0; envp[i]; i++)
        if (spre(envp[i], "NO_ADDR_COMPAT_LAYOUT_FIXUP=")) reexec = 1;

    put("<6>hmgapi-hook: ");
    put(zygote ? "zygote" : "app_process");
    if (reexec) put(" (re-exec)");
    else if (zygote && exists(HOOKDIR "/enable")) {
        if (exists(HOOKDIR "/disable")) put(", hooks off (disable file)");
        else if (!exists(HOOKLIB)) put(", hooks off (no " HOOKLIB ")");
        else {
            starts = bump_starts(&inboot);
            if (starts < 0) put(", hooks off (can't write starts)");
            else if (inboot >= MAXSTARTS || starts >= MAXBOOTS) {
                put(", hooks off (boot guard, starts="); putn(starts); put(", this boot "); putn(inboot); put(")");
            }
            else { use = 1; put(", hooks on, start "); putn(starts + 1); put(" (this boot "); putn(inboot + 1); put(")"); }
        }
    }

    for (i = 0; envp[i] && n < MAXENV - 2; i++)
        if (!(use && spre(envp[i], "LD_PRELOAD="))) env[n++] = envp[i];
    if (use) env[n++] = preload;
    env[n] = 0;

    if (zygote && !reexec && exists(HMGAPID)) put(", hmgapid");
    put(", exec " STOCK);
    flush();
    if (use) start_watcher();
    if (zygote && !reexec && exists(HMGAPID)) start_hmgapid(envp);
    try_exec(STOCK, argv, env);
    put("<4>hmgapi-hook: falling back to " STOCKBAK);
    flush();
    bak_modes();
    try_exec(STOCKBAK, argv, env);
    if (usb_rescue()) { bak_modes(); try_exec(STOCKBAK, argv, env); }
    return 127;
}

__attribute__((naked, noreturn)) void _start(void)
{
    asm volatile("ldr r0,[sp]\n add r1,sp,#4\n add r2,r1,r0,lsl #2\n add r2,r2,#4\n"
                 "bl main\n mov r7,#1\n svc 0\n");
}
