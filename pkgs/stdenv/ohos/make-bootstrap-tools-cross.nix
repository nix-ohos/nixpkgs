# The HarmonyOS bootstrap files, cross-compiled; see
# ../freebsd/make-bootstrap-tools-cross.nix and pkgs/top-level/release-cross.nix.
{
  system ? builtins.currentSystem,
}:

let
  inherit (releaseLib) lib;
  releaseLib = import ../../top-level/release-lib.nix {
    # We're not using any functions from release-lib.nix that look at
    # supportedSystems.
    supportedSystems = [ ];
  };

  make =
    crossSystem:
    import ./make-bootstrap-tools.nix {
      pkgs = releaseLib.pkgsForCross crossSystem system;
    };
in
lib.mapAttrs (n: make) (
  with lib.systems.examples;
  {
    aarch64-unknown-linux-ohos = aarch64-ohos;
  }
)
