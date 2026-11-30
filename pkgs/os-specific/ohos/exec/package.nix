{
  lib,
  stdenv,
  bashNonInteractive,
}:

# Runs "#!" scripts in user space (exec.c), and a bash that starts with it
# preloaded (bash.c). The native HarmonyOS stdenv uses that bash as its shell
# (pkgs/stdenv/ohos).
stdenv.mkDerivation {
  pname = "ohos-exec";
  version = "1";

  srcs = [
    ./exec.c
    ./bash.c
  ];
  dontUnpack = true;

  buildPhase = ''
    runHook preBuild
    $CC -O2 -Wall -fPIC -shared -Wl,--as-needed -o libohos-exec.so ${./exec.c}
    $CC -O2 -Wall -Wl,--as-needed -o bash \
      -DBASH='"${bashNonInteractive}/bin/bash"' -DLIBRARY="\"$out/lib/libohos-exec.so\"" ${./bash.c}
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm555 libohos-exec.so $out/lib/libohos-exec.so
    install -Dm555 bash $out/bin/bash
    runHook postInstall
  '';

  passthru.shellPath = "/bin/bash";

  meta = {
    description = "Runs scripts with any interpreter on HarmonyOS, which only accepts system programs";
    license = lib.licenses.mit;
    platforms = lib.platforms.ohos;
  };
}
