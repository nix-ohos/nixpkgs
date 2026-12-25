# The native standard environment of HarmonyOS (aarch64-ohos).
#
# Like FreeBSD's (../freebsd), it bootstraps in three stages from the files
# that ./make-bootstrap-tools.nix builds:
#
#  - ohos-boot-0 takes every tool from the bootstrap files, including clang.
#    With it, Nixpkgs' own recipes build the LLVM runtimes (compiler-rt,
#    libunwind, libc++), and the system libc package is made from the SDK
#    sysroot.
#  - ohos-boot-1 builds, with the bootstrap clang and those runtimes, every
#    tool of the final stdenv: the LLVM toolchain, the signing tool and the
#    usual Unix tools.
#  - ohos assembles the final stdenv from them; nothing in it comes from the
#    bootstrap files.
#
# The C library is the system's (pkgs/os-specific/ohos/libc.nix). Every ELF
# file a build produces is signed (pkgs/os-specific/ohos/hooks), as HarmonyOS
# runs no other.
{
  lib,
  localSystem,
  config,
  overlays,
  bootstrapFiles ?
    let
      table = {
        aarch64-ohos = import ./bootstrap-files/aarch64-unknown-linux-ohos.nix;
      };
    in
    table.${localSystem.system}
      or (throw "unsupported platform ${localSystem.system} for the HarmonyOS stdenv"),
}:

let
  genericStdenv = import ../generic { defaultConfig = config; };
  inherit (localSystem) system;

  # SYNCME: the LLVM version must match the one in ./make-bootstrap-tools.nix.
  llvmVersion = "21";

  # They need nothing but the tools in initialPath and binary-sign-tool.
  ohosHooks = [
    ../../os-specific/ohos/hooks/sign-hook.sh
    ../../os-specific/ohos/hooks/canonicalise-hook.sh
    ../../os-specific/ohos/hooks/shebang-hook.sh
  ];

  mkExtraBuildCommands =
    cc: compiler-rt:
    ''
      rsrc="$out/resource-root"
      mkdir "$rsrc"
      ln -s "${lib.getLib cc}/lib/clang/${lib.versions.major cc.version}/include" "$rsrc"
      ln -s "${compiler-rt.out}/lib" "$rsrc/lib"
      echo "-resource-dir=$rsrc" >> $out/nix-support/cc-cflags
    '';

  bootstrapArchive = derivation {
    inherit system;
    name = "bootstrap-archive";
    builder = "${bootstrapFiles.unpack}/bin/bash";
    args = [ ./unpack-bootstrap-files.sh ];
    src = bootstrapFiles.unpack;
    inherit (bootstrapFiles) bootstrapTools;
  };

  # Configure scripts need a config.sub and config.guess that know HarmonyOS
  # (see ohos.gnu-config in pkgs/os-specific/ohos/default.nix). Stage 0 has no
  # package set to build that in yet, so it takes the copies in the bootstrap
  # tools, and applies the config.guess patch if they predate it.
  bootstrapConfigScriptsHook = derivation {
    inherit system;
    name = "update-autotools-gnu-config-scripts-hook";
    builder = "${bootstrapArchive}/bin/bash";
    args = [
      "-c"
      ''
        set -e
        mkdir -p "$out/nix-support" "$out/share/gnu-config"
        cp "$archiveGnuConfig/config.sub" "$archiveGnuConfig/config.guess" "$out/share/gnu-config/"
        chmod u+w "$out/share/gnu-config/config.guess"
        if ! grep -q HarmonyOS "$out/share/gnu-config/config.guess"; then
          patch -p1 -d "$out/share/gnu-config" < "$guessPatch"
        fi
        sed "s|@gnu_config@|$out/share/gnu-config|g" "$hook" > "$out/nix-support/setup-hook"
      ''
    ];
    PATH = "${bootstrapArchive}/bin";
    hook = ../../os-specific/ohos/hooks/update-gnu-config.sh;
    archiveGnuConfig = "${bootstrapArchive}/share/gnu-config";
    guessPatch = ../../os-specific/ohos/config-guess.patch;
  };

  # Runs scripts in user space during builds, and the shell that preloads it
  # (see pkgs/os-specific/ohos/exec): HarmonyOS hangs executing a script whose
  # interpreter is not a system program. Stage 0 builds them with the
  # bootstrap compiler directly.
  bootstrapExec = derivation {
    inherit system;
    name = "ohos-exec-bootstrap";
    builder = "${bootstrapArchive}/bin/bash";
    args = [
      "-c"
      ''
        set -e
        mkdir -p "$out/lib"
        mkdir -p "$out/bin"
        cc() {
          clang --target=aarch64-unknown-linux-ohos -nostdinc \
            -isystem "$archive/lib/clang/${llvmVersion}/include" -isystem "$archive/include" \
            -D__MUSL__ -O2 -Wall -fuse-ld=lld "$@" -L"$archive/lib" -lc
        }
        cc -fPIC -shared -nostdlib -o "$out/lib/libohos-exec.so" "$execSrc"
        cc -nostdlib "$archive/lib/Scrt1.o" "$archive/lib/crti.o" -o "$out/bin/bash" \
          -DBASH="\"$archive/bin/bash\"" -DLIBRARY="\"$out/lib/libohos-exec.so\"" "$bashSrc" \
          "$archive/lib/crtn.o" -Wl,-dynamic-linker,/lib/ld-musl-aarch64.so.1 -pie -fPIE
        for f in "$out/lib/libohos-exec.so" "$out/bin/bash"; do
          binary-sign-tool sign -inFile "$f" -outFile "$f" -selfSign 1 > /dev/null
        done
      ''
    ];
    PATH = "${bootstrapArchive}/bin";
    archive = bootstrapArchive;
    execSrc = ../../os-specific/ohos/exec/exec.c;
    bashSrc = ../../os-specific/ohos/exec/bash.c;
  };

  linkBootstrap =
    attrs:
    derivation (
      attrs
      // {
        inherit system;
        name = attrs.name or (baseNameOf (builtins.elemAt attrs.paths 0));
        src = bootstrapArchive;
        builder = "${bootstrapArchive}/bin/bash";
        args =
          if attrs ? setupHook then
            [
              "-e"
              "-c"
              ''
                source ${./link-bootstrap.sh}
                install -Dm644 "$setupHook" "$out/nix-support/setup-hook"
              ''
            ]
          else
            [ ./link-bootstrap.sh ];
        PATH = "${bootstrapArchive}/bin";
      }
    );

  bootstrapTools = {
    # cc-wrapper finds the program with lib.getExe.
    expand-response-params = linkBootstrap { paths = [ "bin/expand-response-params" ]; } // {
      meta.mainProgram = "expand-response-params";
    };
    patchelf = linkBootstrap { paths = [ "bin/patchelf" ]; };
    bashNonInteractive = linkBootstrap {
      paths = [
        "bin/bash"
        "bin/sh"
      ];
      shell = "bin/bash";
      shellPath = "/bin/bash";
    };
    curl = linkBootstrap { paths = [ "bin/curl" ]; };
    unzip = linkBootstrap {
      paths = [ "bin/unzip" ];
      setupHook = ../../by-name/un/unzip/setup-hook.sh;
    };
    coreutils = linkBootstrap {
      name = "coreutils";
      paths = map (p: "bin/" + p) (import ./coreutils-programs.nix);
    };
    diffutils = linkBootstrap {
      name = "diffutils";
      paths = [
        "bin/diff"
        "bin/cmp"
      ];
    };
    findutils = linkBootstrap {
      name = "findutils";
      paths = [
        "bin/find"
        "bin/xargs"
      ];
    };
    patch = linkBootstrap { paths = [ "bin/patch" ]; };
    gnutar = linkBootstrap { paths = [ "bin/tar" ]; };
    gawk = linkBootstrap {
      paths = [
        "bin/awk"
        "bin/gawk"
      ];
    };
    gnumake = linkBootstrap { paths = [ "bin/make" ]; };
    gnugrep = linkBootstrap {
      paths = [
        "bin/grep"
        "bin/egrep"
        "bin/fgrep"
      ];
    };
    gnused = linkBootstrap { paths = [ "bin/sed" ]; };
    gzip = linkBootstrap {
      paths = [
        "bin/gzip"
        "bin/gunzip"
        "bin/zcat"
      ];
    };
    # Stage 0 also uses these as libraries. Expose both the linker and SONAME
    # symlinks alongside the headers.
    bzip2 = linkBootstrap {
      paths = [
        "bin/bzip2"
        "include/bzlib.h"
        "lib/libbz2.so"
        "lib/libbz2.so.1"
      ];
    };
    xz = linkBootstrap {
      paths = [
        "bin/xz"
        "bin/unxz"
        "include/lzma.h"
        "include/lzma"
        "lib/liblzma.so"
        "lib/liblzma.so.5"
      ];
    };
    llvmPackages = {
      clang-unwrapped = linkBootstrap {
        name = "clang";
        paths = [
          "bin/clang"
          "bin/clang++"
          "bin/clang-${llvmVersion}"
          "lib/clang"
        ];
        version = llvmVersion;
      };
      lld = linkBootstrap {
        name = "lld";
        paths = [
          "bin/ld.lld"
          "bin/lld"
        ];
        version = llvmVersion;
      };
      llvm = linkBootstrap {
        name = "llvm";
        paths = map (p: "bin/llvm-" + p) [
          "ar"
          "nm"
          "objcopy"
          "objdump"
          "ranlib"
          "readelf"
          "size"
          "strings"
          "strip"
        ];
        version = llvmVersion;
      };
      # The names bintools-wrapper looks for; see make-bootstrap-tools.nix.
      bintools-unwrapped = linkBootstrap {
        name = "llvm-bintools";
        isLLVM = true;
        version = llvmVersion;
        paths = map (p: "bin/" + p) [
          "ld"
          # The name clang runs for HarmonyOS, which defaults to lld.
          "ld.lld"
          "ar"
          "nm"
          "objcopy"
          "objdump"
          "ranlib"
          "readelf"
          "size"
          "strings"
          "strip"
        ];
      };
    };
    ohos = {
      binary-sign-tool = linkBootstrap {
        paths = [ "bin/binary-sign-tool" ];
        pname = "binary-sign-tool";
      };
    };
  };

  mkStdenv =
    {
      name ? "ohos",
      disallowedRequisites ? _: [ ],
      overrides ?
        prevStage: self: super:
        { },
    }:
    prevStage:
    let
      initialPath = with prevStage; [
        coreutils
        gnutar
        findutils
        gnumake
        gnused
        patchelf
        gnugrep
        gawk
        diffutils
        patch
        bashNonInteractive
        xz
        gzip
        bzip2
        ohos.binary-sign-tool
      ];
      # bash, started with ohos.exec preloaded.
      shell = "${prevStage.ohos.exec}/bin/bash";
      extraNativeBuildInputs = ohosHooks ++ [ prevStage.ohos.updateAutotoolsGnuConfigScriptsHook ];
      stdenvNoCC = genericStdenv {
        inherit
          initialPath
          shell
          fetchurlBoot
          ;
        name = "stdenvNoCC-${name}";
        buildPlatform = localSystem;
        hostPlatform = localSystem;
        targetPlatform = localSystem;
        inherit extraNativeBuildInputs;
        cc = null;
      };
      fetchurlBoot = import ../../build-support/fetchurl {
        inherit lib stdenvNoCC;
        inherit (prevStage) curl;
        inherit (config) hashedMirrors rewriteURL;
      };
      inherit (prevStage.ohos) libc;
      inherit (prevStage.llvmPackages) compiler-rt libunwind;
      bintools = lib.makeOverridable (import ../../build-support/bintools-wrapper) {
        inherit lib stdenvNoCC libc;
        name = "${name}-bintools";
        inherit (prevStage) gnugrep coreutils expand-response-params;
        runtimeShell = shell;
        bintools = prevStage.llvmPackages.bintools-unwrapped;
        propagateDoc = false;
        nativeTools = false;
        nativeLibc = false;
      };
      cc = lib.makeOverridable (import ../../build-support/cc-wrapper) {
        inherit
          lib
          stdenvNoCC
          libc
          bintools
          ;
        name = "${name}-cc";
        inherit (prevStage) gnugrep coreutils expand-response-params;
        inherit (prevStage.llvmPackages) libcxx;
        runtimeShell = shell;
        propagateDoc = false;
        nativeTools = false;
        nativeLibc = false;
        cc = prevStage.llvmPackages.clang-unwrapped;
        isClang = true;
        extraPackages = [
          compiler-rt
          libunwind
        ];
        extraBuildCommands = mkExtraBuildCommands prevStage.llvmPackages.clang-unwrapped compiler-rt;
        # As clangUseLLVM in pkgs/development/compilers/llvm/common, and with
        # the wrapped linker first: clang looks for ld.lld next to itself
        # before PATH, and in the bootstrap tools the unwrapped one is there,
        # which would skip the wrapper's signing and rpath.
        nixSupport = {
          cc-cflags = [
            "-B${bintools}/bin"
            "-rtlib=compiler-rt"
            "-Wno-unused-command-line-argument"
            "-B${compiler-rt}/lib"
            "--unwindlib=libunwind"
            "-lunwind"
          ];
          cc-ldflags = [ "-L${libunwind}/lib" ];
        };
      };
      stdenv = genericStdenv {
        inherit
          initialPath
          shell
          fetchurlBoot
          cc
          ;
        name = "stdenv-${name}";
        buildPlatform = localSystem;
        hostPlatform = localSystem;
        targetPlatform = localSystem;
        inherit extraNativeBuildInputs;
        disallowedRequisites = disallowedRequisites prevStage;
        overrides = overrides prevStage;
        preHook = ''
          export NIX_ENFORCE_PURITY="''${NIX_ENFORCE_PURITY-1}"
          export NIX_ENFORCE_NO_NATIVE="''${NIX_ENFORCE_NO_NATIVE-1}"
          # The HarmonyOS app UID has no passwd entry.
          export USER="''${USER:-''${LOGNAME:-nixbld}}"
          export LOGNAME="''${LOGNAME:-$USER}"
        '';
      };
    in
    {
      inherit config overlays stdenv;
    };

  # Stage 0 has no package set to take the C library and LLVM runtimes from
  # yet; it uses the copies in the bootstrap files for its own compiler.
  bootstrapStage = bootstrapTools // {
    ohos = bootstrapTools.ohos // {
      updateAutotoolsGnuConfigScriptsHook = bootstrapConfigScriptsHook;
      exec = bootstrapExec;
      libc = linkBootstrap {
        name = "ohos-libc";
        paths = [
          "include"
        ]
        ++ map (p: "lib/" + p) [
          "crt1.o"
          "crti.o"
          "crtn.o"
          "rcrt1.o"
          "Scrt1.o"
          "libc.so"
          "libcrypt.a"
          "libdl.a"
          "libm.a"
          "libpthread.a"
          "libresolv.a"
          "librt.a"
          "libutil.a"
          "libxnet.a"
        ];
      };
    };
    llvmPackages = bootstrapTools.llvmPackages // {
      compiler-rt = linkBootstrap {
        name = "compiler-rt";
        paths = [
          "lib/linux"
          "lib/aarch64-linux-ohos"
        ];
      };
      libunwind = linkBootstrap {
        name = "libunwind";
        paths = import ./runtime-libraries.nix "libunwind";
      };
      libcxx = linkBootstrap {
        name = "libcxx";
        paths = [ "include/c++" ] ++ import ./runtime-libraries.nix "libcxx";
        # For cc-wrapper.
        isLLVM = true;
      };
    };
  };
in
[
  (
    { }:
    mkStdenv {
      name = "ohos-boot-0";
      overrides = prevStage: self: super: {
        inherit (bootstrapTools)
          patchelf
          bashNonInteractive
          curl
          unzip
          coreutils
          diffutils
          findutils
          patch
          gnutar
          gawk
          gnumake
          gnugrep
          gnused
          gzip
          bzip2
          xz
          expand-response-params
          ;
        fetchurl = import ../../build-support/fetchurl {
          inherit lib;
          inherit (self) stdenvNoCC;
          inherit (prevStage) curl;
          inherit (config) hashedMirrors rewriteURL;
        };
        curlReal = super.curl;
        # Its documentation would need asciidoc, and with it a Python test suite.
        ninja = super.ninja.override { buildDocs = false; };
        ohos = super.ohos.overrideScope (
          self': super': {
            inherit (bootstrapTools.ohos) binary-sign-tool;
          }
        );
        # Nixpkgs' recipes build the runtimes here, with the bootstrap compiler.
        llvmPackages_21 = super.llvmPackages_21.overrideScope (
          self': super': {
            inherit (bootstrapTools.llvmPackages)
              clang-unwrapped
              lld
              llvm
              bintools-unwrapped
              ;
          }
        );
      };
    } bootstrapStage
  )
  (mkStdenv {
    name = "ohos-boot-1";
    overrides = prevStage: self: super: {
      # The tools of the final stdenv are built here. From the previous stage
      # come only what they are built with, and nothing of it ends up in them.
      curl = prevStage.curlReal;
      inherit (prevStage)
        fetchurl
        python3
        perl
        cmake
        ninja
        bison
        ;
      fetchurlReal = super.fetchurl;
      ohos = super.ohos.overrideScope (
        self': super': {
          inherit (prevStage.ohos) sdk libc;
        }
      );
      llvmPackages_21 = super.llvmPackages_21.overrideScope (
        self': super': {
          inherit (prevStage.llvmPackages)
            compiler-rt-no-libc
            compiler-rt
            libunwind
            libcxx
            ;
          # Its test suite takes long on a device and needs more Python
          # packages. The final package set reuses this LLVM, so run the
          # suite with an explicit test build when needed.
          libllvm = super'.libllvm.overrideAttrs { doCheck = false; };
        }
      );
    };
  })
  (mkStdenv {
    name = "ohos";
    # Keep the bootstrap files and their boot-0 wrappers out of the final closure.
    disallowedRequisites =
      prevStage:
      let
        boot0 = prevStage.stdenv.__bootPackages.stdenv;
      in
      with bootstrapStage;
      [
        bootstrapFiles.bootstrapTools.out
        bootstrapFiles.unpack.out
        bootstrapArchive.out
        bootstrapExec.out
        bootstrapConfigScriptsHook.out
        expand-response-params.out
        patchelf.out
        bashNonInteractive.out
        curl.out
        unzip.out
        coreutils.out
        diffutils.out
        findutils.out
        patch.out
        gnutar.out
        gawk.out
        gnumake.out
        gnugrep.out
        gnused.out
        gzip.out
        bzip2.out
        xz.out
        llvmPackages.clang-unwrapped.out
        llvmPackages.lld.out
        llvmPackages.llvm.out
        llvmPackages.bintools-unwrapped.out
        llvmPackages.compiler-rt.out
        llvmPackages.libunwind.out
        llvmPackages.libcxx.out
        ohos.binary-sign-tool.out
        ohos.libc.out
        boot0.cc.out
        boot0.cc.bintools.out
      ];
    overrides = prevStage: self: super: {
      __bootstrapArchive = bootstrapArchive;
      fetchurl = prevStage.fetchurlReal;
      # Reuse the LLVM tools built for the stdenv instead of building them
      # again, as the Darwin stdenv does; a device takes hours for each.
      llvmPackages_21 =
        let
          llvm = super.llvmPackages_21;
          bootstrapLLVM = prevStage.llvmPackages_21;
          override =
            args:
            (llvm.override args).overrideScope (
              finalLLVM: _:
              {
                inherit (bootstrapLLVM)
                  libllvm
                  compiler-rt-no-libc
                  compiler-rt
                  libunwind
                  libcxx
                  ;
                libclang = bootstrapLLVM.libclang.override { inherit (finalLLVM) libllvm; };
                lld = bootstrapLLVM.lld.override { inherit (finalLLVM) libllvm; };
              }
              // lib.optionalAttrs (super.stdenv.targetPlatform == localSystem) {
                bintools-unwrapped = bootstrapLLVM.bintools-unwrapped.override {
                  inherit (finalLLVM) llvm lld;
                };
              }
            );
        in
        lib.makeOverridable (lib.mirrorFunctionArgs llvm.override override) { };
      ohos = super.ohos.overrideScope (
        self': super': {
          inherit (prevStage.ohos) sdk libc;
        }
      );
    };
  })
]
