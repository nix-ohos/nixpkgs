{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  openssl,
  cjson,
  libboundscheck,
}:

let
  # OpenHarmony's ELFIO adds Sections::del_last, which the tool uses.
  elfio = fetchFromGitHub {
    owner = "openharmony";
    repo = "third_party_elfio";
    tag = "OpenHarmony-v7.0-Release";
    hash = "sha256-NNzirYUMKXwGSg033I1UtGfS9n9LQwhwBMEpL/VaJ+Y=";
  };
in

stdenv.mkDerivation (finalAttrs: {
  pname = "binary-sign-tool";
  version = "7.0";

  src = fetchFromGitHub {
    owner = "openharmony";
    repo = "developtools_hapsigner";
    tag = "OpenHarmony-v${finalAttrs.version}-Release";
    hash = "sha256-sXbllEn7elPi6BUn0+CvEV+hJDlviHINjH0jkjpX62E=";
  };

  patches = [
    ./reproducible-signing.patch
  ];

  # Upstream builds it with OpenHarmony's GN build; this CMake file follows
  # binary_sign_tool/BUILD.gn and its .gni source lists.
  postPatch = ''
    cp ${./CMakeLists.txt} CMakeLists.txt
  '';

  nativeBuildInputs = [
    cmake
    ninja
  ];

  buildInputs = [
    openssl
    cjson
    libboundscheck
  ];

  cmakeFlags = [ (lib.cmakeFeature "ELFIO_INCLUDE_DIR" "${elfio}/elfio") ];

  meta = {
    description = "Code-signing tool for ELF files on HarmonyOS";
    longDescription = ''
      HarmonyOS only runs ELF executables and shared objects that carry a code
      signature. `binary-sign-tool sign -selfSign 1` adds a self-signed one.
    '';
    homepage = "https://gitee.com/openharmony/developtools_hapsigner";
    license = lib.licenses.asl20;
    mainProgram = "binary-sign-tool";
    platforms = lib.platforms.unix;
  };
})
