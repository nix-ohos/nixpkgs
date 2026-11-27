# Built by
#   (import pkgs/stdenv/ohos/make-bootstrap-tools-cross.nix { system = "x86_64-linux"; })
#     .aarch64-unknown-linux-ohos.build
# from nixpkgs b1618101b (ohos-26.11), 2026-11-27.
#
# TODO: the files are not published yet, so the URLs are placeholders. Until
# they are, add the files to the store directly; changing the URLs later does
# not change any store path:
#   nix store add-file --name bootstrap-tools.tar.xz .../bootstrap-tools.tar.xz
#   xz -dc .../unpack.nar.xz | nix-store --restore unpack
#   nix store add-path --name unpack unpack
{
  bootstrapTools = import <nix/fetchurl.nix> {
    url = "https://example.invalid/stdenv/aarch64-unknown-linux-ohos/b1618101b/bootstrap-tools.tar.xz";
    hash = "sha256-xRDSnaw2nuDet3dxFK4j9J+laJuzb4F+HsW0J3fwd7c=";
  };
  unpack = import <nix/fetchurl.nix> {
    url = "https://example.invalid/stdenv/aarch64-unknown-linux-ohos/b1618101b/unpack.nar.xz";
    hash = "sha256-x4UJCLYAfFAhXFmCVPnzRI4+MAzZBCMTlfGNBvW5biI=";
    name = "unpack";
    unpack = true;
  };
}
