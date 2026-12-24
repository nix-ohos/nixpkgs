{
  lib,
  fetchFromGitHub,
  buildGoModule,
  installShellFiles,
  ohos,
  stdenv,
  versionCheckHook,
  makeWrapper,

  writableTmpDirAsHomeHook,
  git,
  openssh,
}:

buildGoModule (finalAttrs: {
  pname = "gh";
  version = "2.106.0";

  __structuredAttrs = true;
  separateDebugInfo = true;

  src = fetchFromGitHub {
    owner = "cli";
    repo = "cli";
    tag = "v${finalAttrs.version}";
    hash = "sha256-TFOPR2dz0rpDWStrnq7GZZC0QoVeMHmVsqkonwi3934=";

    postCheckout = ''
      git -C "$out" log -1 --pretty=%ct > $out/SOURCE_DATE_EPOCH
    '';
  };

  vendorHash = "sha256-n2SJaKih74D/hos0aHrNokWopuF04uoGYlHCxQ/2IGw=";

  nativeBuildInputs = [
    installShellFiles
    makeWrapper
  ]
  ++ lib.optional (
    stdenv.hostPlatform.isOHOS && stdenv.buildPlatform.canExecute stdenv.hostPlatform
  ) ohos.unlockOutputsHook;

  # N.B.: using make (via the generic buildPhase) is intentional.
  buildPhase = null;

  # The custom build script (script/build.go) invoked by make will pick up SOURCE_DATE_EPOCH.
  # It is used as the build date given by gh --version.
  postPatch = ''
    export SOURCE_DATE_EPOCH=$(cat SOURCE_DATE_EPOCH)
  ''
  # Cross-compiling Go sets GO_EXTLINK_ENABLED=1, which causes the build-host
  # helper script/build to invoke the target $CC on a build-arch object file;
  # link the pure-Go helper internally instead.
  + lib.optionalString (stdenv.hostPlatform.isOHOS && stdenv.buildPlatform != stdenv.hostPlatform) ''
    substituteInPlace Makefile \
      --replace-fail \
        'GOOS= GOARCH= GOARM= GOFLAGS= CGO_ENABLED= go build -o $@ $<' \
        'GOOS= GOARCH= GOARM= GOFLAGS= CGO_ENABLED=0 go build -ldflags=-linkmode=internal -o $@ $<'
  '';

  makeFlags = [
    "bin/gh"
  ]
  ++ lib.optionals (stdenv.buildPlatform.canExecute stdenv.hostPlatform) [
    "manpages"
  ];

  env.GH_VERSION = finalAttrs.version;

  installPhase = ''
    runHook preInstall
    installBin bin/gh
    wrapProgram $out/bin/gh \
      --set-default GH_TELEMETRY false
  ''
  + lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    installManPage share/man/*/*.[1-9]

    installShellCompletion --cmd gh \
      --bash <($out/bin/gh completion -s bash) \
      --fish <($out/bin/gh completion -s fish) \
      --zsh <($out/bin/gh completion -s zsh)
  ''
  + ''
    runHook postInstall
  '';

  nativeCheckInputs = [
    openssh
    git
    writableTmpDirAsHomeHook
  ];
  doCheck = true;
  __darwinAllowLocalNetworking = finalAttrs.finalPackage.doCheck;
  # HarmonyOS refuses hard links, which these tests create.
  checkPhase = ''
    runHook preCheck
    go test ${lib.optionalString stdenv.hostPlatform.isOHOS "-skip '^(TestFlagUserAssets|TestGetOrCreateDeviceID)$' "}./...
    runHook postCheck
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  meta = {
    description = "GitHub CLI tool";
    homepage = "https://cli.github.com/";
    downloadPage = "https://github.com/cli/cli";
    changelog = "https://github.com/cli/cli/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.mit;
    mainProgram = "gh";
    maintainers = with lib.maintainers; [
      mdaniels5757
      zowoq
      savtrip
    ];
  };
})
