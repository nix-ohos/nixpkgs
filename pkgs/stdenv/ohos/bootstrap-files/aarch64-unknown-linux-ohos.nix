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
    hash = "sha256-9LAQW/Qx9zAeSq73itIsaQ1ZeEGg+wE6cfHkRxgov+k=";
  };
  unpack = import <nix/fetchurl.nix> {
    url = "https://example.invalid/stdenv/aarch64-unknown-linux-ohos/b1618101b/unpack.nar.xz";
    hash = "sha256-uIaA5eg9zkGWRX7sC60M4qLZorPmsV68K7RIHsKLdgo=";
    name = "unpack";
    unpack = true;
  };
}
