/*
 * Starts bash with libohos-exec preloaded (see exec.c), so that the bash
 * process itself, and not only its children, runs scripts in user space.
 * The native HarmonyOS stdenv uses it as its shell, and thus as the builder
 * of every derivation.
 *
 * BASH and LIBRARY are the absolute paths of the real bash and of the
 * library; they are set when compiling.
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char **argv)
{
    (void) argc;
    const char *old = getenv("LD_PRELOAD");
    if (!old || !*old) {
        setenv("LD_PRELOAD", LIBRARY, 1);
    } else if (!strstr(old, LIBRARY)) {
        size_t n = strlen(LIBRARY) + 1 + strlen(old) + 1;
        char value[n];
        snprintf(value, n, "%s:%s", LIBRARY, old);
        setenv("LD_PRELOAD", value, 1);
    }
    execv(BASH, argv);
    perror(BASH);
    return 127;
}
