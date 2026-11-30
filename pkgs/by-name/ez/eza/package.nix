{
  lib,
  stdenv,
  ohos,
  gitSupport ? true,
  fetchFromGitHub,
  rustPlatform,
  cmake,
  pandoc,
  lowdown,
  pkg-config,
  libgit2,
  zlib,
  installShellFiles,
  versionCheckHook,
  # once eza upstream gets support for setting up a compatibility symlink for exa, we should change
  # the handling here from postInstall to passing the required argument to the builder.
  exaAlias ? true,
}:

let
  # Pandoc needs GHC, which cannot bootstrap on native HarmonyOS.
  useLowdown = stdenv.hostPlatform.isOHOS && stdenv.buildPlatform.isOHOS;
  renderManPage = if useLowdown then "lowdown -s -T man" else "pandoc --standalone -f markdown -t man";
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "eza";
  version = "0.23.5";

  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "eza-community";
    repo = "eza";
    tag = "v${finalAttrs.version}";
    hash = "sha256-4XgPePl90mnQxmTUJfOvIsCcTRSYNBuRUNOb/3kmO1k=";
  };

  cargoHash = "sha256-IRG+mVgU8ZZ8PsxZWqmf3ZjW8fGL0RD0CwIrjsL366I=";

  env.LIBGIT2_NO_VENDOR = 1;

  nativeBuildInputs = [
    cmake
    pkg-config
    installShellFiles
    (if useLowdown then lowdown else pandoc)
  ];
  buildInputs = [
    libgit2
    zlib
  ];

  buildNoDefaultFeatures = true;
  buildFeatures = lib.optional gitSupport "git";

  outputs = [
    "out"
    "man"
  ];

  postInstall = ''
    for page in eza.1 eza_colors.5 eza_colors-explanation.5; do
      sed "s/\$version/v${finalAttrs.version}/g" "man/$page.md" |
        ${renderManPage} >"man/$page"
    done
    installManPage man/eza.1 man/eza_colors.5 man/eza_colors-explanation.5
    installShellCompletion \
      --bash completions/bash/eza \
      --fish completions/fish/eza.fish \
      --zsh completions/zsh/_eza
  ''
  + lib.optionalString exaAlias ''
    ln -s eza $out/bin/exa
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  meta = {
    description = "Modern, maintained replacement for ls";
    longDescription = ''
      eza is a modern replacement for ls. It uses colours for information by
      default, helping you distinguish between many types of files, such as
      whether you are the owner, or in the owning group. It also has extra
      features not present in the original ls, such as viewing the Git status
      for a directory, or recursing into directories with a tree view. eza is
      written in Rust, so it’s small, fast, and portable.
    '';
    homepage = "https://github.com/eza-community/eza";
    changelog = "https://github.com/eza-community/eza/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.eupl12;
    mainProgram = "eza";
    maintainers = with lib.maintainers; [
      cafkafk
      _9glenda
      sigmasquadron
    ];
    platforms = with lib.platforms; unix ++ windows;
  };
}
// lib.optionalAttrs stdenv.hostPlatform.isOHOS {
  # iana-time-zone uses the system Time Service. Link against its SDK stub from
  # a build directory to keep the stub out of the runtime search path.
  preBuild = ''
    sdkLibDir=${ohos.sdk}/sysroot/usr/lib/${stdenv.hostPlatform.parsed.cpu.name}-linux-ohos
    stubDir="$TMPDIR/ohos-time-service"
    mkdir -p "$stubDir"
    cp "$sdkLibDir/libtime_service_ndk.so" "$stubDir/"
    export NIX_LDFLAGS+=" -L$stubDir"
  '';
})
