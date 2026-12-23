{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchpatch,
  bison,
  # boost derivation to use for the src and version.
  # This is used by the boost derivation to build
  # a b2 matching their version (by overriding this
  # argument). Infinite recursion is not an issue
  # since we only look at src and version of boost.
  useBoost ? { },
}:

let
  defaultVersion = "4.4.1";
in

stdenv.mkDerivation {
  pname = "boost-build";
  version = if useBoost ? version then "boost-${useBoost.version}" else defaultVersion;

  src =
    useBoost.src or (fetchFromGitHub {
      owner = "boostorg";
      repo = "build";
      tag = defaultVersion;
      sha256 = "1r4rwlq87ydmsdqrik4ly5iai796qalvw7603mridg2nwcbbnf54";
    });

  # b2 is in a subdirectory of boost source tarballs
  postUnpack = lib.optionalString (useBoost ? src) ''
    sourceRoot="$sourceRoot/tools/build"
  '';

  patches =
    useBoost.boostBuildPatches or [ ]
    ++
      lib.optional
        (
          useBoost ? version
          && lib.versionAtLeast useBoost.version "1.91"
          && lib.versionOlder useBoost.version "1.92"
          && stdenv.hostPlatform.isLoongArch64
        )
        # Fix crash in var_defines when define string is empty
        # https://github.com/boostorg/boost/issues/1141
        (
          fetchpatch {
            url = "https://github.com/boostorg/build/commit/708353cdeb6006757e7c6971283efb53f718ae25.patch";
            hash = "sha256-9WWgQPyiKrvQY1ox6sdWoeksgNPDIy0DAbDOfQKJ5y0=";
          }
        )
    ++ lib.optional (
      useBoost ? version
      && lib.versionAtLeast useBoost.version "1.81"
      && lib.versionOlder useBoost.version "1.88"
    ) ./fix-clang-target.patch;

  postPatch =
    lib.optionalString (useBoost ? version && lib.versionAtLeast useBoost.version "1.80") ''
      # Upstream uses arm64, but nixpkgs uses aarch64.
      substituteInPlace src/tools/clang.jam \
        --replace-fail 'arch = arm64' 'arch = aarch64'
    ''
    + lib.optionalString (useBoost ? version && lib.versionOlder useBoost.version "1.77") ''
      substituteInPlace src/build-system.jam \
        --replace-fail "default-toolset = darwin" "default-toolset = clang-darwin"
    ''
    + lib.optionalString (useBoost ? version && lib.versionAtLeast useBoost.version "1.82") ''
      patchShebangs --build src/engine/build.sh
    ''
    # HarmonyOS's libc also sets the end-of-file indicator when a read of a
    # non-blocking pipe would block. b2 then takes an action's output as ended,
    # closes the pipe, and the action dies of SIGPIPE when it writes again (a
    # compiler printing a warning). Only a read without an error is the end.
    + lib.optionalString stdenv.hostPlatform.isOHOS ''
      substituteInPlace src/engine/execunix.cpp \
        --replace-fail '    return feof( cmdtab[ i ].stream[ s ] );' \
          '    if ( ferror( cmdtab[ i ].stream[ s ] ) && errno == EAGAIN )
          {
              clearerr( cmdtab[ i ].stream[ s ] );
              return 0;
          }
          return feof( cmdtab[ i ].stream[ s ] );'
    '';

  nativeBuildInputs = [
    bison
  ];

  strictDeps = true;

  buildPhase = ''
    runHook preBuild
    ./bootstrap.sh
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    ./b2 ${lib.optionalString (stdenv.cc.isClang) "toolset=clang "}install --prefix="$out"

    # older versions of b2 created this symlink,
    # which we want to support building via useBoost.
    test -e "$out/bin/bjam" || ln -s b2 "$out/bin/bjam"

    runHook postInstall
  '';

  __structuredAttrs = true;

  # The LLVM bintools on HarmonyOS include windres, so the bintools setup hook
  # exports WINDRES and build.sh would embed a Windows resource into b2.
  ${if stdenv.hostPlatform.isOHOS then "env" else null} = {
    B2_DONT_EMBED_MANIFEST = "1";
  };

  meta = {
    homepage = "https://www.boost.org/build/";
    license = lib.licenses.boost;
    platforms = lib.platforms.unix;
    maintainers = [ ];
  };
}
