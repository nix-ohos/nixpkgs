{
  lib,
  buildPackages,
  stdenv,
  mkMesonExecutable,
  writableTmpDirAsHomeHook,

  nix-fetchers,
  nix-fetchers-c,
  nix-store-test-support,

  libgit2,
  zlib,
  rapidcheck,
  gtest,
  runCommand,

  # Configuration Options

  version,
  resolvePath,
}:

mkMesonExecutable (finalAttrs: {
  pname = "nix-fetchers-tests";
  inherit version;

  workDir = ./.;

  buildInputs = [
    nix-fetchers
    nix-store-test-support
    nix-fetchers-c
    rapidcheck
    gtest
    libgit2
  ]
  ++ lib.optionals (lib.versionAtLeast version "2.36pre") [
    zlib
  ];

  mesonFlags = [
  ];

  passthru = {
    tests = {
      run =
        runCommand "${finalAttrs.pname}-run"
          {
            meta.broken = !stdenv.hostPlatform.emulatorAvailable buildPackages;
            # The test data assume the default store directory, which is
            # elsewhere on HarmonyOS.
            ${if stdenv.hostPlatform.isOHOS then "NIX_STORE_DIR" else null} = "/nix/store";
            buildInputs = [ writableTmpDirAsHomeHook ];
          }
          ''
            export _NIX_TEST_UNIT_DATA=${resolvePath ./data}
            ${stdenv.hostPlatform.emulator buildPackages} ${lib.getExe finalAttrs.finalPackage}
            touch $out
          '';
    };
  };

  meta = {
    platforms = lib.platforms.unix ++ lib.platforms.windows;
    mainProgram = finalAttrs.pname + stdenv.hostPlatform.extensions.executable;
  };

})
