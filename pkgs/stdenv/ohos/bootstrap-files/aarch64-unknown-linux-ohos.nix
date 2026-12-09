# Built by
#   (import pkgs/stdenv/ohos/make-bootstrap-tools-cross.nix { system = "x86_64-linux"; })
#     .aarch64-unknown-linux-ohos.build
# from nixpkgs b1618101b (ohos-26.11), 2026-11-27.
# Repacked both archives with lib/libc++.so symlinked to libc++.so.1.
# The signed libc++.so.1 already depends on libc++abi.so.1, and the OHOS
# Clang driver links libc++abi explicitly. The ELF files are byte-identical.
#
# TODO: the files are not published yet, so the URLs are placeholders. Until
# they are, add the files to the store directly; changing the URLs later does
# not change any store path:
#   nix store add-file --name bootstrap-tools.tar.xz .../bootstrap-tools.tar.xz
#   xz -dc .../unpack.nar.xz | nix-store --restore unpack
#   nix store add-path --name unpack unpack
{
  bootstrapTools = import <nix/fetchurl.nix> {
    url = "https://example.invalid/stdenv/aarch64-unknown-linux-ohos/b1618101b-libcxx-symlink/bootstrap-tools.tar.xz";
    hash = "sha256-UHtB5FhhLfd1mcHNSqh45HV6Ou9gD/VbymqTUSMsDQw=";
  };
  unpack = import <nix/fetchurl.nix> {
    url = "https://example.invalid/stdenv/aarch64-unknown-linux-ohos/b1618101b-libcxx-symlink/unpack.nar.xz";
    hash = "sha256-3faOUJX0UHVNjtpC2Sb9OJT2+Yw5k0jnRGUOOj09VhE=";
    name = "unpack";
    unpack = true;
  };
}
