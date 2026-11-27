# PLACEHOLDER, replaced once the files are built.
{
  bootstrapTools = import <nix/fetchurl.nix> {
    url = "https://example.invalid/bootstrap-tools.tar.xz";
    hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
  };
  unpack = import <nix/fetchurl.nix> {
    url = "https://example.invalid/unpack.nar.xz";
    hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
    name = "unpack";
    unpack = true;
  };
}
