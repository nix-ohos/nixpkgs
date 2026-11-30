# HarmonyOS's C library. Like Darwin's libSystem, it is part of the operating
# system: programs load it from /lib/ld-musl-aarch64.so.1, which is also the
# dynamic linker. This package only provides what linking against it needs:
# the libc and kernel headers and the stub libraries from the SDK sysroot.
# Other system library interfaces in the sysroot (the NDK) are left out, so
# that packages never pick them up by accident.
{
  lib,
  stdenvNoCC,
  sdk,
}:

let
  # The sysroot's top-level include entries that belong to the C library
  # (the musl set) or to the kernel interface.
  libcHeaders = [
    "aio.h" "alloca.h" "ar.h" "arpa" "asm-generic" "assert.h" "byteswap.h" "complex.h" "cpio.h"
    "crypt.h" "ctype.h" "dirent.h" "dlfcn.h" "drm" "elf.h" "endian.h" "err.h" "errno.h" "execinfo.h"
    "fcntl.h" "features.h" "fenv.h" "float.h" "fmtmsg.h" "fnmatch.h" "fortify" "ftw.h" "getopt.h"
    "glob.h" "grp.h" "iconv.h" "ifaddrs.h" "info" "inttypes.h" "iso646.h" "langinfo.h" "lastlog.h"
    "libgen.h" "limits.h" "link.h" "linux" "locale.h" "malloc.h" "math.h" "memory.h" "misc"
    "mntent.h" "monetary.h" "mqueue.h" "mtd" "net" "netdb.h" "netinet" "netpacket" "nl_types.h"
    "paths.h" "poll.h" "pthread.h" "pty.h" "pwd.h" "rdma" "regex.h" "resolv.h" "sched.h" "scsi"
    "search.h" "semaphore.h" "setjmp.h" "shadow.h" "signal.h" "sound" "spawn.h" "stdalign.h"
    "stdarg.h" "stdbool.h" "stdc-predef.h" "stddef.h" "stdint.h" "stdio_ext.h" "stdio.h" "stdlib.h"
    "stdnoreturn.h" "string.h" "strings.h" "stropts.h" "sys" "syscall.h" "sysexits.h" "syslog.h"
    "tar.h" "termios.h" "tgmath.h" "threads.h" "time.h" "uchar.h" "ucontext.h" "ulimit.h"
    "unistd.h" "utime.h" "utmp.h" "utmpx.h" "values.h" "video" "wait.h" "wchar.h" "wctype.h"
    "wordexp.h" "xen"
  ];
  # crt files, the libc stub and musl's empty compatibility archives.
  libcLibs = [
    "crt1.o" "crti.o" "crtn.o" "rcrt1.o" "Scrt1.o" "libc.so"
    "libcrypt.a" "libdl.a" "libm.a" "libpthread.a" "libresolv.a" "librt.a" "libutil.a" "libxnet.a"
  ];
  sysroot = "${sdk}/sysroot/usr";
  triple = "aarch64-linux-ohos";
in
stdenvNoCC.mkDerivation {
  pname = "ohos-libc";
  inherit (sdk) version;

  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/include" "$out/lib"
    for entry in ${lib.escapeShellArgs libcHeaders}; do
      cp -r ${sysroot}/include/$entry "$out/include/"
    done
    # Architecture-specific headers (asm/, bits/).
    cp -r ${sysroot}/include/${triple}/. "$out/include/"
    for file in ${lib.escapeShellArgs libcLibs}; do
      cp ${sysroot}/lib/${triple}/$file "$out/lib/"
    done
    chmod -R u+w "$out"

    # The stub exports no gettext functions, but the SDK ships a <libintl.h>
    # anyway; leaving it out (it is not copied above) makes packages use GNU
    # gettext, as on Darwin.
    # <string.h> declares the GNU basename without a prototype, which in C23
    # conflicts with the one in <libgen.h>. musl 1.2.5 dropped the
    # declaration for this reason. The headers have CRLF line endings.
    sed -i '/^char \*basename();\r\?$/d' "$out/include/string.h"
    ! grep -q 'basename()' "$out/include/string.h"
    # CMSG_NXTHDR compares a size_t with a pointer difference, which
    # -Werror=sign-compare rejects; musl 1.2.4 added the cast.
    substituteInPlace "$out/include/sys/socket.h" --replace-fail \
      '>= __MHDR_END(mhdr) - (unsigned char *)(cmsg)' \
      '>= (size_t)(__MHDR_END(mhdr) - (unsigned char *)(cmsg))'
    # __assert_fail does not return, as musl declares it; otherwise a
    # function ending in assert(false) warns about a missing return.
    sed -i 's/^void __assert_fail (/_Noreturn void __assert_fail (/' "$out/include/assert.h"
    grep -q '^_Noreturn void __assert_fail' "$out/include/assert.h"
    runHook postInstall
  '';

  passthru = {
    inherit sdk;
    dynamicLinker = "/lib/ld-musl-aarch64.so.1";
  };

  meta = {
    description = "HarmonyOS system C library: headers and link stubs";
    inherit (sdk.meta) license;
    platforms = lib.platforms.ohos;
  };
}
