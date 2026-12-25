{
  lib,
  stdenv,
  callPackage,
  python3,
  ...
}@args:

callPackage ./generic.nix (
  args
  // {
    version = "0.4.2";
    sha256 = "sha256-iHWwll/jPeYriQ9s15O+f6/kGk5VLtv2QfH+1eu/Re0=";
    # for gitdiff
    extraBuildInputs = [ python3 ];
    patches = [
      ./Make-grepdiff1-test-case-pcre-aware.patch
      ./getenv-signature.patch
    ]
    # rediff reads a field that it never sets, which happens to be zero with
    # the malloc of glibc but not with that of HarmonyOS (tests/addhunk2).
    ++ lib.optional stdenv.hostPlatform.isOHOS ./rediff-discard-offset.patch;
  }
)
