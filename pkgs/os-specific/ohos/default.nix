# Packages specific to HarmonyOS (OpenHarmony), `pkgs.ohos`. See
# pkgs/stdenv/ohos for how they make up the standard environment.
{
  lib,
  newScope,
}:

lib.makeScope newScope (self: {
  binary-sign-tool = self.callPackage ./binary-sign-tool/package.nix { };
})
