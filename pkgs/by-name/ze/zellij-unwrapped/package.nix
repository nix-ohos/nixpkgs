{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  cmake,
  fontconfig,
  installShellFiles,
  libGL,
  libx11,
  libxcursor,
  libxi,
  libxkbcommon,
  pkg-config,
  curl,
  libssh2,
  openssl,
  sqlite,
  wayland,
  writableTmpDirAsHomeHook,
  versionCheckHook,
  nix-update-script,
  ohos,
  withWebServer ? true,
  # The graphical terminal uses winit and glutin, which have no HarmonyOS backend.
  withTerminal ? !stdenv.hostPlatform.isOHOS,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "zellij-unwrapped";
  version = "0.46.0";
  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "zellij-org";
    repo = "zellij";
    tag = "v${finalAttrs.version}";
    hash = "sha256-JpSNWC6jHahirUmnWRZKiVRonFjjIZx9j0V//6t1+iM=";
  };

  # Remove the `vendored_curl` feature in order to link against the libcurl from nixpkgs instead of
  # the vendored one
  postPatch = ''
    substituteInPlace Cargo.toml \
      --replace-fail ', "vendored_curl"' ""
  ''
  + lib.optionalString (!withWebServer) ''
    substituteInPlace Cargo.toml \
      --replace-fail ', "web_server_capability"' ""
  ''
  + lib.optionalString (!withTerminal) ''
    substituteInPlace Cargo.toml \
      --replace-fail ', "terminal"]' "]"
  '';

  # The curl crate 0.4.44 uses socket2 0.4, which does not build for HarmonyOS.
  ${if stdenv.hostPlatform.isOHOS then "cargoPatches" else null} = [ ./ohos-curl.patch ];

  cargoHash =
    if stdenv.hostPlatform.isOHOS then
      "sha256-UUqGzJH/3g/Xm8kokQqCsO9bpse02aQvd7MDJC2r4d8="
    else
      "sha256-i3Vh7w9YeGUkGIsbqA2UIiLtMqsSC+/ehdSDIfTckM8=";

  env.LIBSSH2_SYS_USE_PKG_CONFIG = 1;
  env.OPENSSL_NO_VENDOR = 1;

  nativeBuildInputs = [
    installShellFiles
    pkg-config
    (lib.getDev curl)
  ]
  # aws-lc-sys builds with CMake for OpenHarmony targets.
  ++ lib.optional stdenv.hostPlatform.isOHOS cmake
  ++ lib.optional (
    stdenv.hostPlatform.isOHOS && stdenv.buildPlatform.canExecute stdenv.hostPlatform
  ) ohos.unlockOutputsHook;

  buildInputs = [
    curl
    libssh2
    openssl
    sqlite
  ];

  nativeCheckInputs = [
    writableTmpDirAsHomeHook
  ];

  # The sockets of these tests under the long build directory exceed the 108
  # bytes of sun_path.
  ${if stdenv.hostPlatform.isOHOS then "checkFlags" else null} = [
    "--skip=tests::cli::the_cli_reports_a_refusal_or_a_missing_desktop_app"
    "--skip=tests::cli::the_cli_toggles_the_tray_icon_by_asking_the_desktop_app"
  ];

  nativeInstallCheckInputs = [
    versionCheckHook
  ];
  doInstallCheck = true;
  # Without HOME, zellij looks up the home directory in passwd, which has no
  # entry for HarmonyOS apps.
  ${if stdenv.hostPlatform.isOHOS then "versionCheckKeepEnvironment" else null} = [ "HOME" ];

  # Ensure that we don't vendor curl, but instead link against the libcurl from nixpkgs
  installCheckPhase = lib.optionalString (stdenv.hostPlatform.libc == "glibc") ''
    runHook preInstallCheck

    ldd "$out/bin/zellij" | grep libcurl.so

    runHook postInstallCheck
  '';

  postInstall =
    lib.optionalString stdenv.hostPlatform.isLinux ''
      install -Dm644 assets/dev.zellij.Zellij.desktop -t $out/share/applications
      install -Dm644 assets/dev.zellij.Zellij.metainfo.xml -t $out/share/metainfo

      for size in 128 256 512 1024; do
        install -Dm644 zellij-utils/assets/icons/logo$size.png \
          $out/share/icons/hicolor/''${size}x''${size}/apps/dev.zellij.Zellij.png
      done
    ''
    + lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
      installShellCompletion --cmd zellij \
        --bash <($out/bin/zellij setup --generate-completion bash) \
        --fish <($out/bin/zellij setup --generate-completion fish) \
        --zsh <($out/bin/zellij setup --generate-completion zsh)
    '';

  postFixup = lib.optionalString stdenv.hostPlatform.isLinux ''
    # winit/glutin and system font discovery load these libraries with dlopen.
    patchelf --add-rpath ${
      lib.makeLibraryPath [
        fontconfig
        libGL
        libx11
        libxcursor
        libxi
        libxkbcommon
        wayland
      ]
    } $out/bin/zellij
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Terminal workspace with batteries included";
    homepage = "https://zellij.dev/";
    changelog = "https://github.com/zellij-org/zellij/blob/v${finalAttrs.version}/CHANGELOG.md";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [
      therealansh
      _0x4A6F
      abbe
      matthiasbeyer
      ryan4yin
    ];
    mainProgram = "zellij";
  };
})
