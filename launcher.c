/* CatalinaUpgrade native launcher stub — Detroit Automation Academy.
 * macOS Catalina Upgrade test-7 (identity re-deploy, 2026-12-20).
 *
 * Replaces the test-6 shell-script bundle executable, which handed the
 * app's identity to Terminal. This freestanding Mach-O (x86_64,
 * LC_VERSION_MIN_MACOSX 10.13, no dylib loads, raw BSD syscalls) is the
 * bundle's own executable: About/Dock/menu/Get Info read this bundle.
 * Behaviour is preserved exactly: exec /usr/bin/open -a Terminal
 * <bundle>/Contents/Resources/Upgrade-to-Catalina.command, which
 * resolves its own directory and finds installinstallmacos.py beside
 * it. The upgrade mechanism, gates, dry-run/ARM and surgery guards in
 * that command script are unchanged from test-6.
 */
typedef unsigned long size_t;

#define SYS_EXIT   0x2000001L
#define SYS_WRITE  0x2000004L
#define SYS_EXECVE 0x200003bL
#define SYS_GETCWD 0x2000146L /* __getcwd */

static long sys3(long n, long a, long b, long c) {
    long r;
    __asm__ volatile("syscall" : "=a"(r) : "a"(n), "D"(a), "S"(b), "d"(c)
                     : "rcx", "r11", "memory");
    return r;
}

static size_t slen(const char *s) { size_t n = 0; while (s[n]) n++; return n; }

/* Freestanding: satisfy compiler-emitted libcalls without libSystem.
 * Volatile accesses stop the compiler folding these back into libcalls. */
void *memcpy(void *d, const void *s, size_t n) {
    volatile char *dd = d; const volatile char *ss = s;
    while (n--) *dd++ = *ss++;
    return d;
}
size_t strlen(const char *s) {
    const volatile char *p = s; size_t n = 0;
    while (p[n]) n++;
    return n;
}

static void fail(const char *msg) {
    sys3(SYS_WRITE, 2, (long)msg, (long)slen(msg));
    sys3(SYS_EXIT, 1, 0, 0);
}

/* Entry wrapper: dyld calls LC_MAIN as main(argc, argv, envp, apple);
 * align the stack before any compiled code can spill to it. */
__attribute__((naked)) int main(int argc, char **argv, char **envp, char **apple) {
    __asm__ volatile(
        "andq $-16, %%rsp\n"
        "call _launcher_main\n"
        "movl %%eax, %%edi\n"
        "movq $0x2000001, %%rax\n"
        "syscall\n"
        ::: "memory");
}

int launcher_main(int argc, char **argv, char **envp, char **apple) {
    (void)argc; (void)apple;
    static char exe[4096];
    static char script[4096];
    const char *a0 = (argv && argv[0]) ? argv[0] : "";
    size_t n = 0;

    if (a0[0] == '/') {
        while (a0[n] && n < sizeof(exe) - 1) { exe[n] = a0[n]; n++; }
    } else if (a0[0]) {
        /* Relative invocation (Terminal): prepend cwd. LaunchServices
         * passes an absolute argv[0], so this is only a fallback. */
        long r = sys3(SYS_GETCWD, (long)exe, (long)sizeof(exe), 0);
        if (r < 0) fail("macOS Catalina Upgrade test-7: cannot resolve launcher path\n");
        n = slen(exe);
        if (n + 1 < sizeof(exe)) exe[n++] = '/';
        size_t i = 0;
        while (a0[i] && n < sizeof(exe) - 1) exe[n++] = a0[i++];
    } else {
        fail("macOS Catalina Upgrade test-7: no launcher path\n");
    }
    exe[n] = 0;

    /* script = dirname(exe) + "/../Resources/Upgrade-to-Catalina.command" */
    size_t cut = n;
    while (cut > 0 && exe[cut - 1] != '/') cut--;
    if (cut == 0) fail("macOS Catalina Upgrade test-7: bad launcher path\n");
    const char *suffix = "../Resources/Upgrade-to-Catalina.command";
    size_t m = 0;
    while (m < cut && m < sizeof(script) - 1) { script[m] = exe[m]; m++; }
    size_t i = 0;
    while (suffix[i] && m < sizeof(script) - 1) script[m++] = suffix[i++];
    script[m] = 0;

    char *args[5];
    args[0] = (char *)"open";
    args[1] = (char *)"-a";
    args[2] = (char *)"Terminal";
    args[3] = script;
    args[4] = 0;
    sys3(SYS_EXECVE, (long)"/usr/bin/open", (long)args, (long)envp);
    fail("macOS Catalina Upgrade test-7: cannot exec /usr/bin/open\n");
    return 1;
}
