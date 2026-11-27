# Packages specific to HarmonyOS (OpenHarmony), `pkgs.ohos`. See
# pkgs/stdenv/ohos for how they make up the standard environment.
{
  lib,
  newScope,
  gnu-config,
  makeSetupHook,
  removeReferencesTo,
}:

lib.makeScope newScope (self: {
  # Where Nix lives on HarmonyOS: the private storage of the terminal app
  # (HiShell), at the same path on every device. The root file system is
  # read-only, so there is no /nix.
  nixPrefix = "/data/storage/el2/base/files/nix";

  binary-sign-tool = self.callPackage ./binary-sign-tool/package.nix { };

  sdk = self.callPackage ./sdk.nix { };

  libc = self.callPackage ./libc.nix { };

  # Signs every ELF executable and shared object in the outputs (fixup), and
  # keeps the libc stub out of their runtime dependencies.
  signHook = makeSetupHook {
    name = "ohos-sign-hook";
    substitutions = {
      signTool = lib.getExe self.binary-sign-tool;
      removeReferencesTo = lib.getExe removeReferencesTo;
    };
  } ./hooks/sign-hook.sh;

  # Makes scripts run on HarmonyOS, whose kernel only accepts system programs
  # as script interpreters.
  shebangHook = makeSetupHook {
    name = "ohos-shebang-hook";
    substitutions.storeDir = builtins.storeDir;
  } ./hooks/shebang-hook.sh;

  # config.sub does not know HarmonyOS yet. A separate copy, so that other
  # platforms keep using the unchanged gnu-config.
  gnu-config = gnu-config.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace config.sub \
        --replace-fail 'llvm* | musl* | newlib*' 'llvm* | musl* | ohos* | newlib*' \
        --replace-fail 'linux-mlibc*- | linux-musl*- | linux-newlib*-' \
                       'linux-mlibc*- | linux-musl*- | linux-ohos*- | linux-newlib*-'
    '';
  });

  updateAutotoolsGnuConfigScriptsHook = makeSetupHook {
    name = "update-autotools-gnu-config-scripts-hook";
    substitutions.gnu_config = self.gnu-config;
    meta.license = lib.licenses.mit;
  } ../../build-support/setup-hooks/update-autotools-gnu-config-scripts.sh;
})
