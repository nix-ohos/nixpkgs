{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchpatch2,
  nix,
  rustPlatform,
  installShellFiles,
  ohos,
}:
let
  version = "0.5.4";
in
rustPlatform.buildRustPackage rec {
  inherit version;
  pname = "mdbook";

  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "rust-lang";
    repo = "mdBook";
    tag = "v${version}";
    hash = "sha256-1bUMFxPpb9H/pRdCOX0u8Tn8RPmJElDs7o9t5JtRFuU=";
  };

  cargoHash = "sha256-OmlcPZuQ1RbyFrF5tuztucgtCA544UHJxEaXh/mfSHQ=";

  nativeBuildInputs = [
    installShellFiles
  ]
  ++ lib.optional (
    stdenv.hostPlatform.isOHOS && stdenv.buildPlatform.canExecute stdenv.hostPlatform
  ) ohos.unlockOutputsHook;

  # Several tests run an example with `cargo run`, which copies the example
  # into place each time when it cannot hard link it, as on HarmonyOS. Run in
  # parallel, a test can then try to run the copy while another writes it.
  ${if stdenv.hostPlatform.isOHOS then "dontUseCargoParallelTests" else null} = true;

  postInstall = lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    installShellCompletion --cmd mdbook \
      --bash <($out/bin/mdbook completions bash) \
      --fish <($out/bin/mdbook completions fish) \
      --zsh  <($out/bin/mdbook completions zsh )
  '';

  passthru = {
    tests = {
      inherit nix;
    };
  };

  meta = {
    description = "Create books from MarkDown";
    mainProgram = "mdbook";
    homepage = "https://github.com/rust-lang/mdBook";
    changelog = "https://github.com/rust-lang/mdBook/blob/v${version}/CHANGELOG.md";
    license = lib.licenses.mpl20;
    maintainers = with lib.maintainers; [
      Frostman
      matthiasbeyer
    ];
  };
}
