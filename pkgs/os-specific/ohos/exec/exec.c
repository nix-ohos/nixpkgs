/*
 * libohos-exec: runs "#!" scripts in user space.
 *
 * HarmonyOS only accepts system programs as script interpreters: when a
 * script names any other interpreter, such as a bash from the Nix store,
 * execve() never returns. Loaded with LD_PRELOAD, this library looks at the
 * file before it is executed and, for a script, executes the interpreter
 * itself, with the arguments the kernel would have given it:
 *
 *     interpreter [optional-argument] script-path argv[1] ...
 *
 * Interpreters that are scripts themselves are followed, up to the depth
 * Linux allows. Everything else goes to the system unchanged.
 *
 * The C library calls its own execve() internally, so the exec and
 * posix_spawn families are provided here as well, on top of execve().
 * Nothing here allocates memory: these functions may run in the child of
 * vfork().
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <spawn.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

extern char **environ;

#define MAX_DEPTH 4
#define LINE_MAX_LEN 256

typedef int (*execve_fn)(const char *, char *const[], char *const[]);
typedef int (*posix_spawn_fn)(pid_t *, const char *, const posix_spawn_file_actions_t *,
                              const posix_spawnattr_t *, char *const[], char *const[]);

static execve_fn real_execve;
static posix_spawn_fn real_posix_spawn;
static posix_spawn_fn real_posix_spawnp;

__attribute__((constructor)) static void init(void)
{
    real_execve = (execve_fn) dlsym(RTLD_NEXT, "execve");
    real_posix_spawn = (posix_spawn_fn) dlsym(RTLD_NEXT, "posix_spawn");
    real_posix_spawnp = (posix_spawn_fn) dlsym(RTLD_NEXT, "posix_spawnp");
}

/* Reads the "#!" line of an executable file into buf. Returns 0 and sets
   *interp and *arg (NULL if none) for a script, -1 otherwise. */
static int read_shebang(const char *path, char *buf, char **interp, char **arg)
{
    if (access(path, X_OK) != 0)
        return -1;
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0)
        return -1;
    ssize_t n = read(fd, buf, LINE_MAX_LEN - 1);
    close(fd);
    if (n < 3 || buf[0] != '#' || buf[1] != '!')
        return -1;
    buf[n] = 0;
    char *end = memchr(buf, '\n', n);
    if (end)
        *end = 0;
    char *p = buf + 2;
    while (*p == ' ' || *p == '\t')
        p++;
    if (!*p)
        return -1;
    *interp = p;
    while (*p && *p != ' ' && *p != '\t')
        p++;
    if (*p) {
        *p++ = 0;
        while (*p == ' ' || *p == '\t')
            p++;
    }
    char *q = p + strlen(p);
    while (q > p && (q[-1] == ' ' || q[-1] == '\t'))
        *--q = 0;
    *arg = *p ? p : NULL;
    return 0;
}

typedef int (*run_fn)(const char *path, char *const argv[], void *ctx);

/* Calls run on the program that finally executes path. */
static int resolve(const char *path, char *const argv[], int depth, run_fn run, void *ctx)
{
    char buf[LINE_MAX_LEN];
    char *interp, *arg;
    if (depth >= MAX_DEPTH || read_shebang(path, buf, &interp, &arg) != 0)
        return run(path, argv, ctx);

    size_t argc = 0;
    if (argv)
        while (argv[argc])
            argc++;
    char *newargv[argc + 4];
    size_t i = 0;
    newargv[i++] = interp;
    if (arg)
        newargv[i++] = arg;
    newargv[i++] = (char *) path;
    for (size_t j = 1; j < argc; j++)
        newargv[i++] = argv[j];
    newargv[i] = NULL;
    return resolve(interp, newargv, depth + 1, run, ctx);
}

static int run_execve(const char *path, char *const argv[], void *ctx)
{
    return real_execve(path, argv, (char *const *) ctx);
}

int execve(const char *path, char *const argv[], char *const envp[])
{
    return resolve(path, argv, 0, run_execve, (void *) envp);
}

int execv(const char *path, char *const argv[])
{
    return execve(path, argv, environ);
}

/* As musl's. */
int execvpe(const char *file, char *const argv[], char *const envp[])
{
    const char *p, *z, *path = getenv("PATH");
    size_t l, k;
    int seen_eacces = 0;

    errno = ENOENT;
    if (!*file)
        return -1;
    if (strchr(file, '/'))
        return execve(file, argv, envp);
    if (!path)
        path = "/usr/local/bin:/bin:/usr/bin";
    k = strnlen(file, NAME_MAX + 1);
    if (k > NAME_MAX) {
        errno = ENAMETOOLONG;
        return -1;
    }
    l = strnlen(path, PATH_MAX - 1) + 1;
    for (p = path;; p = z) {
        char b[l + k + 1];
        z = strchrnul(p, ':');
        if ((size_t) (z - p) >= l) {
            if (!*z++)
                break;
            continue;
        }
        memcpy(b, p, z - p);
        b[z - p] = '/';
        memcpy(b + (z - p) + (z > p), file, k + 1);
        execve(b, argv, envp);
        switch (errno) {
        case EACCES:
            seen_eacces = 1;
        case ENOENT:
        case ENOTDIR:
            break;
        default:
            return -1;
        }
        if (!*z++)
            break;
    }
    if (seen_eacces)
        errno = EACCES;
    return -1;
}

int execvp(const char *file, char *const argv[])
{
    return execvpe(file, argv, environ);
}

#define COLLECT_ARGS(argv, arg0, ap, last)                  \
    size_t argc_ = 1;                                       \
    va_start(ap, arg0);                                     \
    while (va_arg(ap, char *))                              \
        argc_++;                                            \
    va_end(ap);                                             \
    char *argv[argc_ + 1];                                  \
    argv[0] = (char *) arg0;                                \
    va_start(ap, arg0);                                     \
    for (size_t i_ = 1; i_ <= argc_; i_++)                  \
        argv[i_] = va_arg(ap, char *);                      \
    last;                                                   \
    va_end(ap)

int execl(const char *path, const char *arg0, ...)
{
    va_list ap;
    COLLECT_ARGS(argv, arg0, ap, (void) 0);
    return execve(path, argv, environ);
}

int execlp(const char *file, const char *arg0, ...)
{
    va_list ap;
    COLLECT_ARGS(argv, arg0, ap, (void) 0);
    return execvpe(file, argv, environ);
}

int execle(const char *path, const char *arg0, ...)
{
    va_list ap;
    char **envp;
    COLLECT_ARGS(argv, arg0, ap, envp = va_arg(ap, char **));
    return execve(path, argv, envp);
}

struct spawn_ctx {
    pid_t *pid;
    const posix_spawn_file_actions_t *fa;
    const posix_spawnattr_t *attr;
    char *const *envp;
};

static int run_spawn(const char *path, char *const argv[], void *ctx)
{
    struct spawn_ctx *c = ctx;
    return real_posix_spawn(c->pid, path, c->fa, c->attr, argv, c->envp);
}

int posix_spawn(pid_t *pid, const char *path, const posix_spawn_file_actions_t *fa,
                const posix_spawnattr_t *attr, char *const argv[], char *const envp[])
{
    struct spawn_ctx c = {pid, fa, attr, envp};
    return resolve(path, argv, 0, run_spawn, &c);
}

int posix_spawnp(pid_t *pid, const char *file, const posix_spawn_file_actions_t *fa,
                 const posix_spawnattr_t *attr, char *const argv[], char *const envp[])
{
    struct spawn_ctx c = {pid, fa, attr, envp};
    if (strchr(file, '/'))
        return resolve(file, argv, 0, run_spawn, &c);

    /* Find the program as execvp would, then spawn it by its path. */
    const char *p, *z, *path = getenv("PATH");
    size_t k = strnlen(file, NAME_MAX + 1), l;
    if (!*file || k > NAME_MAX)
        return real_posix_spawnp(pid, file, fa, attr, argv, envp);
    if (!path)
        path = "/usr/local/bin:/bin:/usr/bin";
    l = strnlen(path, PATH_MAX - 1) + 1;
    for (p = path;; p = z) {
        char b[l + k + 1];
        z = strchrnul(p, ':');
        if ((size_t) (z - p) < l) {
            memcpy(b, p, z - p);
            b[z - p] = '/';
            memcpy(b + (z - p) + (z > p), file, k + 1);
            if (access(b, X_OK) == 0)
                return resolve(b, argv, 0, run_spawn, &c);
        }
        if (!*z++)
            break;
    }
    return real_posix_spawnp(pid, file, fa, attr, argv, envp);
}
