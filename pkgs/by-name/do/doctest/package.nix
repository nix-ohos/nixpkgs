{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "doctest";
  version = "2.5.3";

  src = fetchFromGitHub {
    owner = "doctest";
    repo = "doctest";
    tag = "v${finalAttrs.version}";
    hash = "sha256-+/IEISqN9HdaCJ0udLVUitOUziLvF/D3POecZMoXuho=";
  };

  nativeBuildInputs = [ cmake ];

  cmakeFlags =
    lib.optionals stdenv.hostPlatform.isStatic [
      # One of the examples tests shared library support
      # and fails linking.
      "-DDOCTEST_WITH_TESTS=OFF"
    ]
    # With clang, DOCTEST_BREAK_INTO_DEBUGGER() is __builtin_debugtrap(), which
    # is `brk #0xf000` on AArch64. SIGTRAP leaves the PC on the brk, so when the
    # debugger test's handler returns, the brk runs again, forever.
    ++ lib.optionals stdenv.hostPlatform.isOHOS [
      (lib.cmakeFeature "CMAKE_CTEST_ARGUMENTS" "--exclude-regex;^doctest/test_debugger")
    ];

  doCheck = true;

  meta = {
    changelog = "https://github.com/doctest/doctest/releases/tag/${finalAttrs.src.tag}";
    homepage = "https://github.com/doctest/doctest";
    description = "Fastest feature-rich C++11/14/17/20 single-header testing framework";
    platforms = lib.platforms.all;
    license = lib.licenses.mit;
    maintainers = [ lib.maintainers.nim65s ];
  };
})
