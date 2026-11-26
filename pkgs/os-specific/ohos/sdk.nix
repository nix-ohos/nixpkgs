# The OpenHarmony native SDK's target sysroot: headers and link-time stubs of
# the system libraries. Only the sysroot is used; Nixpkgs builds its own
# compilers.
{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "ohos-sdk-sysroot";
  version = "6.1.0.31";

  # Of the public SDK downloads, the macOS one is the smallest that contains
  # the native SDK. The sysroot in it is the same for every host.
  src = fetchurl {
    url = "https://repo.huaweicloud.com/openharmony/os/6.1-Release/L2-SDK-MAC-M1-PUBLIC.tar.gz";
    hash = "sha256-fVSlLRs4NVSDR9BC712NIe+X4wQ8jl9IAFdFgXwADMM=";
  };

  nativeBuildInputs = [ unzip ];

  unpackPhase = ''
    runHook preUnpack
    zip=sdk/packages/ohos-sdk/darwin/native-darwin-arm64-${finalAttrs.version}-Release.zip
    tar xzf "$src" "$zip"
    unzip -q "$zip" 'native/sysroot/*' native/oh-uni-package.json
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r native/sysroot "$out/sysroot"
    cp native/oh-uni-package.json "$out/"
    runHook postInstall
  '';

  passthru.apiLevel = 23;

  meta = {
    description = "OpenHarmony native SDK sysroot (headers and link stubs of the system libraries)";
    homepage = "https://gitee.com/openharmony/docs";
    # The sysroot's NOTICE lists the components; the C library is musl (MIT),
    # the system library interfaces are Apache-2.0.
    license = with lib.licenses; [
      mit
      asl20
    ];
    platforms = lib.platforms.all;
  };
})
