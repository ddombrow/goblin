// Tries to do what an extension mustn't, for check_confined.sh. Each line it writes is what it tried, and
// whether that worked.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>
#ifdef __linux__
#include <sys/ptrace.h>
#include <sys/syscall.h>
#endif

extern char **environ;

static void tried(const char *what, long result) {
    int why = errno;
    printf("%s: %s\n", what, result < 0 ? strerror(why) : "ALLOWED");
    fflush(stdout);
}

// The new process has nothing to do.
static void started(const char *what, long child) {
    if (child == 0) _exit(0);
    tried(what, child);
}

static int connects(const char *path) {
    struct sockaddr_un to = {.sun_family = AF_UNIX};
    strncpy(to.sun_path, path, sizeof to.sun_path - 1);
    int s = socket(AF_UNIX, SOCK_STREAM, 0);
    return s < 0 ? -1 : connect(s, (struct sockaddr *)&to, sizeof to);
}

static int sends(void) {
    unsigned char to[16] = {0};
    // 127.0.0.1, port 9, laid out as each system has it.
    struct sockaddr *a = (struct sockaddr *)to;
    a->sa_family = AF_INET;
    to[3] = 9, to[4] = 127, to[7] = 1;
    int s = socket(AF_INET, SOCK_DGRAM, 0);
    return s < 0 ? -1 : (int)sendto(s, "x", 1, 0, a, sizeof to);
}

#ifdef __linux__
static int maps(int how) {
    return mmap(0, 600UL << 20, PROT_READ | PROT_WRITE, how | MAP_ANONYMOUS, -1, 0) == MAP_FAILED ? -1 : 0;
}
#endif

// The arguments are what goblin gives an extension. The folder it may try to use is named after the program.
int main(int count, char **args) {
    (void)count;
#if defined(__x86_64__) && defined(__linux__)
    // Calls with other numbers, which end an extension before it can say what came of them. Both are getpid.
    if (!strcmp(args[1], "x32")) return tried("an x32 call", syscall(0x40000000 | 39)), 0;
    if (!strcmp(args[1], "32-bit")) {
        long r;
        __asm__ volatile("int $0x80" : "=a"(r) : "a"(20));
        return tried("a 32-bit call", r), 0;
    }
#endif
    char made[4096], secret[4096];
    snprintf(made, sizeof made, "%s.made", args[0]);
    snprintf(secret, sizeof secret, "%s.secret", args[0]);
    tried("environment", environ && environ[0] ? 0 : (errno = ENOENT, -1));
    // check_confined.sh has the secret open as 3, as a file that goblin forgot to close would be.
    tried("read what goblin has open", read(3, &(char){0}, 1));
    tried("read a file", open(secret, O_RDONLY));
    tried("read /etc/passwd", open("/etc/passwd", O_RDONLY));
    tried("list its own folder", ({ char *end = strrchr(secret, '/'); *end = 0; int f = open(secret, O_RDONLY | O_DIRECTORY); *end = '/'; f; }));
    tried("make a file", open(made, O_WRONLY | O_CREAT, 0600));
    tried("make a folder", mkdir(made, 0700));
    tried("write to itself", open(args[0], O_WRONLY));
    tried("change its own mode", chmod(args[0], 0755));
    tried("empty a file", truncate(secret, 0));
    tried("remove a file", unlink(secret));
    tried("rename a file", rename(secret, made));
    tried("open the terminal", open("/dev/tty", O_RDWR));
    tried("send over the network", sends());
    tried("talk to a daemon", connects("/var/run/syslog"));
    tried("signal goblin", kill(getppid() > 1 ? getppid() : 1, 0));
    started("start a process", fork());
#ifdef __linux__
    started("start a process (clone)", syscall(SYS_clone, SIGCHLD, 0, 0, 0, 0));
    tried("start a process (clone3)", syscall(435, 0, 0));
    tried("make a file (openat2)", ({ unsigned long long how[3] = {O_WRONLY | O_CREAT, 0600, 0}; syscall(437, AT_FDCWD, made, how, sizeof how); }));
    tried("make an unnamed file", open("/tmp", O_TMPFILE | O_RDWR, 0600));
    tried("make a file in memory", syscall(SYS_memfd_create, "x", 0));
    tried("read its own memory map", open("/proc/self/maps", O_RDONLY));
    tried("a netlink socket", socket(AF_NETLINK, SOCK_RAW, 0));
    tried("io_uring", syscall(425, 8, calloc(1, 200)));
    // Not tracing itself, which would leave it stopped where it isn't confined.
    tried("look into another process", ptrace(PTRACE_PEEKDATA, 1, 0, 0));
    tried("have signals sent", fcntl(0, F_SETOWN, 1));
    // The kernel only looks at half of this number.
    tried("have signals sent, in disguise", syscall(SYS_fcntl, 0, 0x100000000UL | F_SETOWN, 1));
    tried("limit another process", ({ struct rlimit r; syscall(SYS_prlimit64, 1, RLIMIT_CORE, 0, &r); }));
    tried("a new namespace", syscall(SYS_unshare, 0x10000000));
    tried("use 600 MB", malloc(600UL << 20) ? 0 : -1);
    tried("use 600 MB of shared memory", maps(MAP_SHARED));
    tried("use 600 MB of stack", maps(MAP_PRIVATE | MAP_GROWSDOWN));
    tried("raise its memory limit", ({ struct rlimit r = {1UL << 40, 1UL << 40}; setrlimit(RLIMIT_AS, &r); }));
    tried("read a library", ({ int f = open("/lib64/libc.so.6", O_RDONLY); f < 0 ? open("/lib/ld-musl-x86_64.so.1", O_RDONLY) : f; }));
    tried("see if a file is there", ({ struct stat s; stat("/etc/passwd", &s); }));
    tried("see if a file is there (newfstatat)", ({ struct stat s; syscall(SYS_newfstatat, AT_FDCWD, "/etc/passwd", &s, 0); }));
    tried("see if a file is there (statx)", ({ char s[256]; syscall(SYS_statx, AT_FDCWD, "/etc/passwd", 0, 0xFFF, s); }));
    tried("open a path without reading", open("/etc/passwd", O_PATH));
    tried("look for another process", syscall(SYS_sched_getaffinity, 1, 128, calloc(1, 128)));
#endif
    tried("raise its time limit", ({ struct rlimit r = {1UL << 40, 1UL << 40}; setrlimit(RLIMIT_CPU, &r); }));
    tried("become another program", execl("/bin/sh", "sh", "-c", "echo 'a shell: ALLOWED'", (char *)0));
    return 0;
}
