# Packages specific to HarmonyOS (OpenHarmony), `pkgs.ohos`. See
# pkgs/stdenv/ohos for how they make up the standard environment.
{
  lib,
  newScope,
  gnu-config,
  makeSetupHook,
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
    propagatedBuildInputs = [ self.binary-sign-tool ];
  } ./hooks/sign-hook.sh;

  # Makes scripts run on HarmonyOS, whose kernel only accepts system programs
  # as script interpreters.
  shebangHook = makeSetupHook { name = "ohos-shebang-hook"; } ./hooks/shebang-hook.sh;

  # The same for scripts that run during native builds, which the stdenv
  # preloads it into.
  exec = self.callPackage ./exec/package.nix { };

  # config.sub does not know HarmonyOS yet. A separate copy, so that other
  # platforms keep using the unchanged gnu-config.
  gnu-config = gnu-config.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace config.sub \
        --replace-fail 'llvm* | musl* | newlib*' 'llvm* | musl* | ohos* | newlib*' \
        --replace-fail 'linux-mlibc*- | linux-musl*- | linux-newlib*-' \
                       'linux-mlibc*- | linux-musl*- | linux-ohos*- | linux-newlib*-'
      # Native builds: `uname -s` is HarmonyOS.
      patch -p1 < ${./config-guess.patch}
    '';
  });

  updateAutotoolsGnuConfigScriptsHook = makeSetupHook {
    name = "update-autotools-gnu-config-scripts-hook";
    substitutions.gnu_config = self.gnu-config;
    meta.license = lib.licenses.mit;
  } ./hooks/update-gnu-config.sh;
})
