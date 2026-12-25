{
  lib,
  stdenv,
  fetchurl,
  autoreconfHook,
  yodl,
  perl,
  groff,
  util-linuxMinimal,
  texinfo,
  ncurses,
  pcre2,
  pkg-config,
  buildPackages,
  nixosTests,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "zsh";
  version = "5.9.2";
  outputs = [
    "out"
    "doc"
    "info"
    "man"
  ];

  src = fetchurl {
    url = "mirror://sourceforge/zsh/zsh-${finalAttrs.version}.tar.xz";
    sha256 = "sha256-NvpzQ3S0R4NYLOwJvNZ4IuL5ksd57BYkq1WW3weNL4E=";
  };

  patches = [
    # fix location of timezone data for TZ= completion
    ./tz_completion.patch
  ];

  strictDeps = true;
  nativeBuildInputs = [
    autoreconfHook
    perl
    groff
    texinfo
    pkg-config
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    util-linuxMinimal
    yodl
  ];

  buildInputs = [
    ncurses
    pcre2
  ];

  env.PCRE_CONFIG = lib.getExe' (lib.getDev pcre2) "pcre2-config";

  configureFlags = [
    "--enable-maildir-support"
    "--enable-multibyte"
    "--with-tcsetpgrp"
    "--enable-pcre"
    "--enable-zshenv=${placeholder "out"}/etc/zshenv"
    "--disable-site-fndir"
    # --enable-function-subdirs is not enabled due to it being slow at runtime in some cases
  ]
  ++ lib.optionals (stdenv.hostPlatform != stdenv.buildPlatform && !stdenv.hostPlatform.isStatic) [
    # Also see: https://github.com/buildroot/buildroot/commit/2f32e668aa880c2d4a2cce6c789b7ca7ed6221ba
    "zsh_cv_shared_environ=yes"
    "zsh_cv_shared_tgetent=yes"
    "zsh_cv_shared_tigetstr=yes"
    "zsh_cv_sys_dynamic_clash_ok=yes"
    "zsh_cv_sys_dynamic_rtld_global=yes"
    "zsh_cv_sys_dynamic_execsyms=yes"
    "zsh_cv_sys_dynamic_strip_exe=yes"
    "zsh_cv_sys_dynamic_strip_lib=yes"
  ];

  # HarmonyOS's dynamic linker does not let a library loaded by dlopen use the
  # symbols of another one loaded with RTLD_GLOBAL, which modules that use
  # other modules rely on. Link the modules they use into the shell, as
  # INSTALL suggests for such systems.
  ${if stdenv.hostPlatform.isOHOS then "postConfigure" else null} = ''
    sed -i -E 's,^(name=zsh/(zle|complete|net/tcp) .*)link=dynamic auto=yes,\1link=static auto=no,' config.modules
    for m in zle complete net/tcp; do
      grep -q "^name=zsh/$m .*link=static" config.modules
    done
  '';

  # the zsh/zpty module is not available on hydra
  # so skip groups Y Z
  checkFlags = map (T: "TESTNUM=${T}") (lib.stringToCharacters "ABCDEVW");

  # XXX: think/discuss about this, also with respect to nixos vs nix-on-X
  postInstall =
    let
      # HarmonyOS locks the mode of an ELF file once it has run, and the fixup
      # phase still changes it; so run the copy in the build tree there.
      zshToRun = if stdenv.hostPlatform.isOHOS then "Src/zsh" else "$out/bin/zsh";
    in
    ''
          make install.info install.html
          mkdir -p $out/etc/
          cat > $out/etc/zshenv <<EOF
      if test -e /etc/NIXOS; then
        if test -r /etc/zshenv; then
          . /etc/zshenv
        else
          emulate bash
          alias shopt=false
          if [ -z "\$__NIXOS_SET_ENVIRONMENT_DONE" ]; then
            . /etc/set-environment
          fi
          unalias shopt
          emulate zsh
        fi
        if test -r /etc/zshenv.local; then
          . /etc/zshenv.local
        fi
      else
        # on non-nixos we just source the global /etc/zshenv as if we did
        # not use the configure flag
        if test -r /etc/zshenv; then
          . /etc/zshenv
        fi
      fi
      EOF
          ${
            if stdenv.hostPlatform == stdenv.buildPlatform then
              ''
                ${zshToRun} -c "zcompile $out/etc/zshenv"
              ''
            else
              ''
                ${lib.getBin buildPackages.zsh}/bin/zsh -c "zcompile $out/etc/zshenv"
              ''
          }
          mv $out/etc/zshenv $out/etc/zshenv_zwc_is_used

          rm $out/bin/zsh-${finalAttrs.version}
          mkdir -p $out/share/doc/
          mv $out/share/zsh/htmldoc $out/share/doc/zsh-${finalAttrs.version}
    '';
  # XXX: patch zsh to take zwc if newer _or equal_

  postFixup = ''
    HOST_PATH=$out/bin:$HOST_PATH patchShebangs --host $out/share/zsh/*/functions
  '';

  meta = {
    description = "Z shell";
    longDescription = ''
      Zsh is a UNIX command interpreter (shell) usable as an interactive login
      shell and as a shell script command processor.  Of the standard shells,
      zsh most closely resembles ksh but includes many enhancements.  Zsh has
      command line editing, builtin spelling correction, programmable command
      completion, shell functions (with autoloading), a history mechanism, and
      a host of other features.
    '';
    license = [
      lib.licenses.mit-modern
      # The upstream package includes some non-MIT-licensed third-party
      # completion scripts, so we list those licenses here.
      # Some of these scripts may be removed from future zsh releases:
      # see https://www.zsh.org/mla/workers/2026/msg00725.html
      lib.licenses.gpl2Only # _osc, _qdbus, _zypper
      lib.licenses.gpl2Plus # _darcs
    ];
    homepage = "https://www.zsh.org/";
    maintainers = with lib.maintainers; [
      pSub
      artturin
      doronbehar
    ];
    platforms = lib.platforms.unix;
    mainProgram = "zsh";
  };

  passthru = {
    shellPath = "/bin/zsh";
    tests = {
      inherit (nixosTests) oh-my-zsh;
    };
  };
})
