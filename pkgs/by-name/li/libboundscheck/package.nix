{
  lib,
  stdenv,
  fetchFromGitHub,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "libboundscheck";
  # The OpenHarmony 7.0 release pins this commit.
  version = "0-unstable-2025-06-16";

  src = fetchFromGitHub {
    owner = "openharmony";
    repo = "third_party_bounds_checking_function";
    rev = "61baa7a3eb9347efca58397d1d0504faa96d79f0";
    hash = "sha256-MmtvcYH9nIXp0iOE8Meog5+uxwYaBSsR2e4M/BYpnnU=";
  };

  # The upstream Makefile only builds a GCC-flavoured shared library; a static
  # library is all its users (binary-sign-tool) need.
  buildPhase = ''
    runHook preBuild
    for source in src/*.c; do
      $CC -O2 -fPIC -DNDEBUG -Iinclude -c "$source" -o "''${source%.c}.o"
    done
    $AR rcs libboundscheck.a src/*.o
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 include/securec.h include/securectype.h -t "$out/include"
    install -Dm644 libboundscheck.a -t "$out/lib"
    runHook postInstall
  '';

  meta = {
    description = "Bounds-checking C library functions (securec) used by OpenHarmony";
    homepage = "https://gitee.com/openharmony/third_party_bounds_checking_function";
    license = lib.licenses.mulan-psl2;
    platforms = lib.platforms.unix;
  };
})
