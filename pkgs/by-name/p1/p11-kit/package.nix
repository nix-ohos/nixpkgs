{
  lib,
  stdenv,
  fetchFromGitHub,
  meson,
  ninja,
  pkg-config,
  libtasn1,
  libxslt,
  docbook-xsl-nons,
  docbook_xml_dtd_43,
  gettext,
  libffi,
  libintl,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "p11-kit";
  version = "0.26.5";

  src = fetchFromGitHub {
    owner = "p11-glue";
    repo = "p11-kit";
    tag = finalAttrs.version;
    hash = "sha256-KfMdSxCYnAFns6z1G+PMwRsGJjduQROxwYH1lj61SB0=";
    fetchSubmodules = true;
  };

  outputs = [
    "out"
    "bin"
    "dev"
  ];

  strictDeps = true;

  nativeBuildInputs = [
    meson
    ninja
    pkg-config
    libtasn1 # asn1Parser
    libxslt # xsltproc
    docbook-xsl-nons
    docbook_xml_dtd_43
    gettext
  ];

  buildInputs = [
    libffi
    libtasn1
    libintl
  ];

  mesonFlags = [
    "--sysconfdir=/etc"
    (lib.mesonBool "man" true)
    (lib.mesonEnable "systemd" false)
    (lib.mesonOption "bashcompdir" "${placeholder "bin"}/share/bash-completion/completions")
    (lib.mesonOption "trust_paths" (
      lib.concatStringsSep ":" [
        "/etc/ssl/trust-source" # p11-kit trust source
        "/etc/ssl/certs/ca-certificates.crt" # NixOS + Debian/Ubuntu/Arch/Gentoo...
        "/etc/pki/tls/certs/ca-bundle.crt" # Fedora/CentOS
        "/var/lib/ca-certificates/ca-bundle.pem" # openSUSE
        "/etc/ssl/cert.pem" # Darwin/macOS
      ]
    ))
  ];

  doCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;

  postPatch = ''
    # Install sample config files to $out/etc even though they will be loaded from /etc.
    substituteInPlace p11-kit/meson.build \
      --replace-fail 'install_dir: prefix / p11_system_config' "install_dir: '$out/etc/pkcs11'"
  ''
  + lib.optionalString stdenv.hostPlatform.isOHOS ''
    # HarmonyOS refuses hard links. Move the temporary file into place with a
    # rename that, like link(), fails if the name is taken.
    substituteInPlace trust/save.c \
      --replace-fail 'link (file->temp, path)' \
                     'renameat2 (AT_FDCWD, file->temp, AT_FDCWD, path, RENAME_NOREPLACE)'
    # Without HOME, ~ expands through the passwd entry, which the build user
    # does not have here.
    substituteInPlace common/test-path.c \
      --replace-fail 'assert (strstr (path, "this/is/my/path") != NULL);' \
                     'assert (path == NULL || strstr (path, "this/is/my/path") != NULL);'
    # The server tests put their socket under TMPDIR, the build directory,
    # whose path is long enough here that the socket's exceeds the 108 bytes
    # of a Unix socket address.
    substituteInPlace p11-kit/meson.build \
      --replace-fail "p11_kit_tests += 'test-server'" ""
    substituteInPlace p11-kit/test-server.sh \
      --replace-fail 'test_server_access() {' 'test_server_access() {
    skip "socket path too long in the build directory"
    return'
  '';

  preCheck = ''
    # Tests run in fakeroot for non-root users (with Nix single-user install)
    if [ "$(id -u)" != "0" ]; then
      export FAKED_MODE=1
    fi
  '';

  __structuredAttrs = true;

  meta = {
    description = "Library for loading and sharing PKCS#11 modules";
    longDescription = ''
      Provides a way to load and enumerate PKCS#11 modules.
      Provides a standard configuration setup for installing
      PKCS#11 modules in such a way that they're discoverable.
    '';
    homepage = "https://p11-glue.github.io/p11-glue/p11-kit.html";
    changelog = [
      "https://github.com/p11-glue/p11-kit/raw/${finalAttrs.version}/NEWS"
      "https://github.com/p11-glue/p11-kit/releases/tag/${finalAttrs.version}"
    ];
    platforms = lib.platforms.all;
    badPlatforms = [
      # https://github.com/p11-glue/p11-kit/issues/355#issuecomment-778777141
      lib.systems.inspect.platformPatterns.isStatic
    ];
    license = lib.licenses.bsd3;
    mainProgram = "p11-kit";
    identifiers.cpeParts = lib.meta.cpeFullVersionWithVendor "p11-kit_project" finalAttrs.version;
  };
})
