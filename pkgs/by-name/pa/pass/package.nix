{
  stdenv,
  lib,
  pkgs,
  fetchurl,
  bash,
  buildEnv,
  coreutils,
  findutils,
  gnugrep,
  gnused,
  getopt,
  git,
  tree,
  gnupg,
  openssl,
  which,
  openssh,
  procps,
  qrencode,
  makeWrapper,
  pass,

  xclip ? null,
  xdotool ? null,
  dmenu ? null,
  # HarmonyOS has no X server, so xclip, xdotool and dmenu cannot work there.
  x11Support ? !stdenv.hostPlatform.isDarwin && !stdenv.hostPlatform.isOHOS,
  dmenuSupport ? (x11Support || waylandSupport),
  waylandSupport ? false,
  wl-clipboard ? null,
  ydotool ? null,
  dmenu-wayland ? null,

  # For backwards-compatibility
  tombPluginSupport ? false,
}:

assert x11Support -> xclip != null;
assert waylandSupport -> wl-clipboard != null;

assert dmenuSupport -> x11Support || waylandSupport;
assert dmenuSupport && x11Support -> dmenu != null && xdotool != null;
assert dmenuSupport && waylandSupport -> dmenu-wayland != null && ydotool != null;

let
  passExtensions = import ./extensions { inherit pkgs; };

  env = lib.makeOverridable (
    {
      pass,
      brokenExtensions ? [ ],
    }:
    extensions:
    let
      selected = [
        pass
      ]
      # Mark extensions who don't support passage as broken for now
      ++ extensions (
        lib.mapAttrs (
          extensionName: extensionDerivation:
          if (lib.lists.elem extensionName brokenExtensions) then
            extensionDerivation.overrideAttrs (prev: final: { meta.broken = true; })
          else
            extensionDerivation
        ) passExtensions
      )
      ++ lib.optional tombPluginSupport passExtensions.tomb;
    in
    buildEnv {
      name = "${pass.meta.mainProgram}-env";
      paths = selected;
      nativeBuildInputs = [ makeWrapper ];
      buildInputs = lib.concatMap (x: x.buildInputs) selected;

      postBuild = ''
        files=$(find $out/bin/ -type f -exec readlink -f {} \;)
        if [ -L $out/bin ]; then
          rm $out/bin
          mkdir $out/bin
        fi

        for i in $files; do
          if ! [ "$(readlink -f "$out/bin/$(basename $i)")" = "$i" ]; then
            ln -sf $i $out/bin/$(basename $i)
          fi
        done

        wrapProgram $out/bin/${pass.meta.mainProgram} \
          --set SYSTEM_EXTENSION_DIR "$out/lib/password-store/extensions"
      ''
      + lib.optionalString dmenuSupport ''
        wrapProgram $out/bin/passmenu \
          --set SYSTEM_EXTENSION_DIR "$out/lib/password-store/extensions"
      '';
      meta.mainProgram = pass.meta.mainProgram;
    }
  );
in

stdenv.mkDerivation rec {
  version = "1.7.4";
  pname = "password-store";

  src = fetchurl {
    url = "https://git.zx2c4.com/password-store/snapshot/${pname}-${version}.tar.xz";
    sha256 = "1h4k6w7g8pr169p5w9n6mkdhxl3pw51zphx7www6pvgjb7vgmafg";
  };

  patches = [
    ./set-correct-program-name-for-sleep.patch
    ./extension-dir.patch
  ]
  ++ lib.optional stdenv.hostPlatform.isDarwin ./no-darwin-getopt.patch;

  nativeBuildInputs = [ makeWrapper ];

  buildInputs = [ bash ];

  installFlags = [
    "PREFIX=$(out)"
    "WITH_ALLCOMP=yes"
  ];

  postInstall = lib.optionalString dmenuSupport ''
    cp "contrib/dmenu/passmenu" "$out/bin/"
  '';

  wrapperPathPrefix = lib.makeBinPath (
    [
      coreutils
      findutils
      getopt
      gnugrep
      gnused
      tree
      which
      openssh
      procps
      qrencode
    ]
    ++ lib.optional stdenv.hostPlatform.isDarwin openssl
    ++ lib.optional x11Support xclip
    ++ lib.optional waylandSupport wl-clipboard
    ++ lib.optionals (waylandSupport && dmenuSupport) [
      ydotool
      dmenu-wayland
    ]
    ++ lib.optionals (x11Support && dmenuSupport) [
      xdotool
      dmenu
    ]
  );

  wrapperPathSuffix = lib.makeBinPath [
    git
    gnupg
  ];

  postFixup = ''
    # Fix program name in --help
    substituteInPlace $out/bin/pass \
      --replace 'PROGRAM="''${0##*/}"' "PROGRAM=pass"

    # Ensure all dependencies are in PATH
    wrapProgram $out/bin/pass \
      --prefix PATH : "${wrapperPathPrefix}" \
      --suffix PATH : "${wrapperPathSuffix}"
  ''
  + lib.optionalString dmenuSupport ''
    # We just wrap passmenu with the same PATH as pass. It doesn't
    # need all the tools in there but it doesn't hurt either.
    wrapProgram $out/bin/passmenu \
      --prefix PATH : "$out/bin:${wrapperPathPrefix}" \
      --suffix PATH : "${wrapperPathSuffix}"
  '';

  # Turn "check" into "installcheck", since we want to test our pass,
  # not the one before the fixup.
  postPatch = ''
    patchShebangs tests

    substituteInPlace src/password-store.sh \
      --replace "@out@" "$out"

    # the turning
    sed -i -e 's@^PASS=.*''$@PASS=$out/bin/pass@' \
           -e 's@^GPGS=.*''$@GPG=${gnupg}/bin/gpg2@' \
           -e '/which gpg/ d' \
      tests/setup.sh
  ''
  + lib.optionalString stdenv.hostPlatform.isDarwin ''
    # 'pass edit' uses hdid, which is not available from the sandbox.
    rm -f tests/t0200-edit-tests.sh
    rm -f tests/t0010-generate-tests.sh
    rm -f tests/t0020-show-tests.sh
    rm -f tests/t0050-mv-tests.sh
    rm -f tests/t0100-insert-tests.sh
    rm -f tests/t0300-reencryption.sh
    rm -f tests/t0400-grep.sh
  ''
  # Without a sandbox, the build directory has a long path, and the socket of
  # gpg-agent in tests/gnupg exceeds the 108 bytes of a socket address. Use a
  # copy at the top of the build directory.
  + lib.optionalString stdenv.hostPlatform.isOHOS ''
    cp -r tests/gnupg "$NIX_BUILD_TOP/gnupg"
    substituteInPlace tests/setup.sh \
      --replace-fail 'export GNUPGHOME="$TEST_HOME/gnupg/"' 'export GNUPGHOME="$NIX_BUILD_TOP/gnupg/"'

    # Apps may not create files in /dev/shm, though its mode allows it. Fall
    # back to TMPDIR when that fails, as on systems without /dev/shm.
    substituteInPlace src/password-store.sh \
      --replace-fail $'-x /dev/shm ]]; then\n\t\tSECURE_TMPDIR="$(mktemp -d "/dev/shm/$template")"' \
        $'-x /dev/shm ]] && SECURE_TMPDIR="$(mktemp -d "/dev/shm/$template" 2>/dev/null)"; then'

    # On hmdfs, where the home directory is, files belong to another user and
    # to a group of the app, so the app can only enter directories that this
    # group may search. Keep that permission, which umask 077 removes.
    substituteInPlace src/password-store.sh \
      --replace-fail 'umask "''${PASSWORD_STORE_UMASK:-077}"' 'umask "''${PASSWORD_STORE_UMASK:-027}"'
    substituteInPlace man/pass.1 \
      --replace-fail 'by default \fI077\fP' 'by default \fI027\fP'
  '';

  doCheck = false;

  doInstallCheck = true;
  nativeInstallCheckInputs = [ git ];
  installCheckTarget = "test";

  passthru = {
    extensions = passExtensions;
    withExtensions = env { pass = pass; };
  };

  meta = {
    description = "Stores, retrieves, generates, and synchronizes passwords securely";
    homepage = "https://www.passwordstore.org/";
    license = lib.licenses.gpl2Plus;
    mainProgram = "pass";
    maintainers = with lib.maintainers; [
      fpletz
      tadfisher
      globin
      ryan4yin
    ];
    platforms = lib.platforms.unix;

    longDescription = ''
      pass is a very simple password store that keeps passwords inside gpg2
      encrypted files inside a simple directory tree residing at
      ~/.password-store. The pass utility provides a series of commands for
      manipulating the password store, allowing the user to add, remove, edit,
      synchronize, generate, and manipulate passwords.
    '';
  };
}
