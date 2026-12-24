{
  stdenv,
  lib,
  rustPlatform,
  fetchFromGitHub,
  installShellFiles,
  ohos,
  rust-jemalloc-sys,
  testers,
  fd,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "fd";
  version = "10.5.2";

  src = fetchFromGitHub {
    owner = "sharkdp";
    repo = "fd";
    rev = "v${finalAttrs.version}";
    hash = "sha256-ItdMZ7tsXgaf4ggFIH4CViMcKQMBymOi5cJN+HJAW5k=";
  };

  cargoHash = "sha256-Yg/bd0utsPAhOXF8QVNBT68EuGC8iprVvuMOGe72wzs=";

  nativeBuildInputs = [
    installShellFiles
  ]
  ++ lib.optional (
    stdenv.hostPlatform.isOHOS && stdenv.buildPlatform.canExecute stdenv.hostPlatform
  ) ohos.unlockOutputsHook;

  # On HarmonyOS jemalloc crashes when threads exit (in tsd_cleanup), so fd uses
  # the system allocator there.
  buildInputs = lib.optional (!stdenv.hostPlatform.isOHOS) rust-jemalloc-sys;
  ${if stdenv.hostPlatform.isOHOS then "buildNoDefaultFeatures" else null} = true;
  ${if stdenv.hostPlatform.isOHOS then "buildFeatures" else null} = [ "completions" ];

  # skip flaky test
  checkFlags = [
    "--skip=test_owner_current_group"
    # Fails if the filesystem performs UTF-8 validation (such as ZFS with utf8only=on)
    "--skip=test_exec_invalid_utf8"
    "--skip=test_invalid_utf8"
  ]
  # Assumes that the user is not root, but HarmonyOS apps have
  # CAP_DAC_OVERRIDE, so any execute bit makes a file executable for them.
  ++ lib.optional stdenv.hostPlatform.isOHOS "--skip=test_type_executable";

  postInstall = ''
    installManPage doc/fd.1
  ''
  + lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    installShellCompletion --cmd fd \
      --bash <($out/bin/fd --gen-completions bash) \
      --fish <($out/bin/fd --gen-completions fish)
    installShellCompletion --zsh contrib/completion/_fd
  '';

  passthru.tests.version = testers.testVersion {
    package = fd;
  };

  meta = {
    description = "Simple, fast and user-friendly alternative to find";
    longDescription = ''
      `fd` is a simple, fast and user-friendly alternative to `find`.

      While it does not seek to mirror all of `find`'s powerful functionality,
      it provides sensible (opinionated) defaults for 80% of the use cases.
    '';
    homepage = "https://github.com/sharkdp/fd";
    changelog = "https://github.com/sharkdp/fd/blob/v${finalAttrs.version}/CHANGELOG.md";
    license =
      with lib.licenses;
      OR [
        asl20
        mit
      ];
    maintainers = with lib.maintainers; [
      dywedir
      ma27
      zowoq
      matthiasbeyer
    ];
    mainProgram = "fd";
  };
})
