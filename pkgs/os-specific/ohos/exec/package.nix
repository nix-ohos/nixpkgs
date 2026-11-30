{
  lib,
  stdenv,
}:

# Runs "#!" scripts in user space; see exec.c. The native HarmonyOS stdenv
# preloads it into every build (pkgs/stdenv/ohos).
stdenv.mkDerivation {
  pname = "ohos-exec";
  version = "1";

  src = ./exec.c;
  dontUnpack = true;

  buildPhase = ''
    runHook preBuild
    $CC -O2 -Wall -fPIC -shared -Wl,--as-needed -o libohos-exec.so $src
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm555 libohos-exec.so $out/lib/libohos-exec.so
    runHook postInstall
  '';

  meta = {
    description = "Runs scripts with any interpreter on HarmonyOS, which only accepts system programs";
    license = lib.licenses.mit;
    platforms = lib.platforms.ohos;
  };
}
