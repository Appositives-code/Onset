// Onset's privileged helper. Runs as root from launchd and accepts a short, fixed list
// of commands from one user over a local socket. It never runs a shell.
#include "../CSMC/smc.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <signal.h>
#include <time.h>
#include <poll.h>
#include <fcntl.h>
#include <spawn.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <sys/stat.h>

#define SOCK "/var/run/app.cove.helper.sock"
#define HOT 92.0
#define QUIET_LIMIT 15
static int manual = 0; static time_t lastSeen = 0;
static volatile sig_atomic_t quitting = 0;
static void onsig(int s) { (void)s; quitting = 1; }

static int fans(void) { double n = 0; return onset_smc_read("FNum", &n, 0) ? 0 : (int)n; }
static int set_manual(int i, int on) {
    char k[5]; snprintf(k, 5, "F%dMd", i);
    double v;
    if (!onset_smc_read(k, &v, 0)) return onset_smc_write(k, on);
    if (onset_smc_read("FS! ", &v, 0)) return -1;
    int m = (int)v; m = on ? (m | (1 << i)) : (m & ~(1 << i));
    return onset_smc_write("FS! ", m);
}
#if defined(__arm64__)
// On Apple silicon macOS keeps the fans. Nothing is written unless something left one on manual.
static int fan_auto(void) {
    int bad = 0;
    for (int i = 0; i < fans(); i++) { char k[5]; double v; snprintf(k, 5, "F%dMd", i); if (!onset_smc_read(k, &v, 0) && v == 1) bad |= set_manual(i, 0); }
    return bad;
}
static int fan_pct(int p) { (void)p; return -1; }
#else
static int fan_auto(void) {
    int bad = 0;
    for (int i = 0; i < fans(); i++) bad |= set_manual(i, 0);
    if (!bad) manual = 0;
    return bad;
}
static int fan_pct(int p) {
    if (p < 0 || p > 100 || fans() == 0) return -1;
    int bad = 0;
    for (int i = 0; i < fans(); i++) {
        char k[5]; double lo, hi;
        snprintf(k, 5, "F%dMn", i); if (onset_smc_read(k, &lo, 0)) { bad = 1; continue; }
        snprintf(k, 5, "F%dMx", i); if (onset_smc_read(k, &hi, 0) || hi <= lo) { bad = 1; continue; }
        if (set_manual(i, 1)) { bad = 1; continue; }
        manual = 1;
        snprintf(k, 5, "F%dTg", i); if (onset_smc_write(k, lo + (hi - lo) * p / 100.0)) bad = 1;
    }
    if (bad) fan_auto();
    return bad;
}
#endif
static double hottest(void) {
    // Intel only. Fans are never held by hand on Apple silicon, where these don't exist.
    const char *ks[] = {"TCMX", "TCXC", "TC0E", "TC0F", "TC1C", "TC2C", "TC3C", "TC4C"};
    double m = -1, v;
    for (int i = 0; i < 8; i++) if (!onset_smc_read(ks[i], &v, 0) && v > m && v < 130) m = v;
    return m;
}
static int pmset(const char *key, const char *val) {
    char *av[] = {"/usr/bin/pmset", "-a", (char *)key, (char *)val, NULL}, *ev[] = {NULL};
    pid_t p; int st = 0;
    if (posix_spawn(&p, av[0], NULL, NULL, av, ev)) return -1;
    while (waitpid(p, &st, 0) < 0) if (!quitting) continue; else break;
    return WIFEXITED(st) ? WEXITSTATUS(st) : -1;
}
static const char *handle(char *l) {
    l[strcspn(l, "\r\n")] = 0;
    lastSeen = time(NULL);
    int r = -1;
    if (!strcmp(l, "ping")) return manual ? "ok manual\n" : "ok auto\n";
    if (!strcmp(l, "fan auto")) r = fan_auto();
    else if (!strncmp(l, "fan ", 4)) {
        char *e; long p = strtol(l + 4, &e, 10);
        if (e == l + 4 || *e || p < 0 || p > 100) return "err range\n";
#if defined(__arm64__)
        return "err fans\n";
#endif
        double t = hottest();
        if (t < 0) return "err no temperature reading\n";
        if (t >= HOT) return "err hot\n";
        r = fan_pct((int)p);
    }
    else if (!strcmp(l, "lowpower 0")) r = pmset("lowpowermode", "0");
    else if (!strcmp(l, "lowpower 1")) r = pmset("lowpowermode", "1");
    else if (!strcmp(l, "highpower 0")) r = pmset("highpowermode", "0");
    else if (!strcmp(l, "highpower 1")) r = pmset("highpowermode", "1");
    else if (!strcmp(l, "gpu 0")) r = pmset("gpuswitch", "0");
    else if (!strcmp(l, "gpu 1")) r = pmset("gpuswitch", "1");
    else if (!strcmp(l, "gpu 2")) r = pmset("gpuswitch", "2");
    else if (!strcmp(l, "lid 0")) r = pmset("disablesleep", "0");
    else if (!strcmp(l, "lid 1")) r = pmset("disablesleep", "1");
    else return "err unknown\n";
    return r ? "err failed\n" : "ok\n";
}
int main(int c, char **v) {
    if (c == 2 && !strcmp(v[1], "--check")) { printf("fans %d hottest %.1f\n", fans(), hottest()); return 0; }
    if (c != 3 || strcmp(v[1], "--uid") || geteuid() != 0) { fprintf(stderr, "must be started by launchd\n"); return 2; }
    uid_t owner = (uid_t)strtoul(v[2], NULL, 10);
    if (owner == 0) return 2;
    struct sigaction sa = {0}; sa.sa_handler = onsig;
    sigaction(SIGTERM, &sa, NULL); sigaction(SIGINT, &sa, NULL); signal(SIGPIPE, SIG_IGN);
    unlink(SOCK);
    int s = socket(AF_UNIX, SOCK_STREAM, 0);
    struct sockaddr_un a = {0}; a.sun_family = AF_UNIX; strlcpy(a.sun_path, SOCK, sizeof a.sun_path);
    umask(0177);
    if (s < 0 || bind(s, (struct sockaddr *)&a, sizeof a) || chown(SOCK, owner, 0) || listen(s, 4)) return 3;
    while (!quitting) {
        struct pollfd pf = {s, POLLIN, 0};
        int n = poll(&pf, 1, 2000);
        if (n > 0) {
            int f = accept(s, NULL, NULL);
            if (f >= 0) {
                uid_t u = (uid_t)-1; gid_t g;
                struct timeval tv = {1, 0}; setsockopt(f, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
                char b[64]; ssize_t k;
                if (!getpeereid(f, &u, &g) && u == owner && (k = read(f, b, 63)) > 0) {
                    b[k] = 0; const char *r = handle(b); write(f, r, strlen(r));
                }
                close(f);
            }
        }
        // Give the fans back if the app has gone quiet, or the CPU is hot or unreadable.
        if (manual) { double t = hottest(); if (time(NULL) - lastSeen > QUIET_LIMIT || t < 0 || t >= HOT) fan_auto(); }
    }
    if (manual) fan_auto();
    unlink(SOCK); return 0;
}
