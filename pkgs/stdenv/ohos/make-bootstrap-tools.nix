# The HarmonyOS bootstrap files: `unpack.nar.xz`, the few tools that unpack
# `bootstrap-tools.tar.xz`, which holds what stage 0 of ./default.nix needs.
# Built from Nixpkgs; on another platform through ./make-bootstrap-tools-cross.nix.
#
# Every ELF file is made relocatable (its RUNPATH is relative to $ORIGIN, and
# no store paths remain), then signed, since HarmonyOS refuses unsigned ones.
# Nothing has to change when the archives are unpacked, so the signatures stay
# valid.
{
  pkgs ? import ../../.. { },
}:
let
  inherit (pkgs) lib runCommand closureInfo;
  # Tools that run on the build platform. (Not named after packages in the
  # lists below, which `with pkgs` would otherwise resolve to these.)
  inherit (pkgs.buildPackages) dumpnar rsync nukeReferences;
  buildPatchelf = pkgs.buildPackages.patchelf;
  signTool = lib.getExe pkgs.buildPackages.ohos.binary-sign-tool;
  objcopy = lib.getExe' pkgs.buildPackages.llvmPackages.llvm "llvm-objcopy";

  # SYNCME: the LLVM version must match the one in ./default.nix.
  llvmPackages = pkgs.llvmPackages_21;

  pack-all =
    packCmd: name: paths: fixups:
    runCommand name
      {
        nativeBuildInputs = [
          rsync
          dumpnar
          buildPatchelf
          nukeReferences
        ];
      }
      ''
        base=$PWD
        for f in $(cat ${closureInfo { rootPaths = paths; }}/store-paths); do
          (cd "$f" && rsync --safe-links --chmod=u+w -a . "$base")
        done
        cd "$base"
        rm -rf nix nix-support

        ${fixups}

        # Scripts would refer to interpreters by store path; ./unpack-bootstrap-files.sh
        # recreates the few that stage 0 uses.
        for f in $(find . -type f -perm -0100); do
          if [ "$(head -c 2 "$f")" = "#!" ]; then
            rm "$f"
          fi
        done
        find . -xtype l -delete

        isOhosElf() {
          # An executable (2) or shared object (3) for AArch64 (183).
          [ "$(od -An -tx1 -N4 "$1" | tr -d ' \n')" = 7f454c46 ] || return 1
          case "$(od -An -tu2 -j16 -N4 "$1" | tr -s ' ' | sed 's/^ //')" in
            "2 183" | "3 183") return 0 ;;
          esac
          return 1
        }

        for f in $(find . -type f); do
          isOhosElf "$f" || continue
          # The signature is redone below. binary-sign-tool only replaces a
          # .codesign section that comes last, which patchelf can change.
          ${objcopy} --remove-section .codesign "$f"
          if [ -n "$(patchelf --print-interpreter "$f" 2>/dev/null)" ] || patchelf --print-soname "$f" > /dev/null 2>&1; then
            rel=$(realpath --relative-to="$(dirname "$f")" "$base/lib")
            patchelf --set-rpath "\$ORIGIN/$rel" "$f"
          fi
        done
        nuke-refs $(find . -type f)
        for f in $(find . -type f); do
          isOhosElf "$f" || continue
          ${signTool} sign -inFile "$f" -outFile "$f.signed" -selfSign 1 > sign.log 2>&1 \
            || { cat sign.log; exit 1; }
          grep -q success sign.log || { cat sign.log; exit 1; }
          chmod --reference="$f" "$f.signed"
          mv "$f.signed" "$f"
        done
        rm -f sign.log

        # The modes Nix gives store files. Once HarmonyOS has run a signed
        # file, its mode can no longer change, and the unpacked tools run
        # before Nix registers them. (tar sets the times to 1.)
        chmod -R a-w .

        ${packCmd}
      '';
  nar-all = pack-all "dumpnar . | xz -9 -e -T $NIX_BUILD_CORES > $out";
  tar-all = pack-all "XZ_OPT=\"-9 -e -T $NIX_BUILD_CORES\" tar cJf $out --hard-dereference --sort=name --numeric-owner --owner=0 --group=0 --mtime=@1 .";

  coreutils-big = pkgs.coreutils.override { singleBinary = false; };
in
rec {
  unpack =
    nar-all "unpack.nar.xz"
      [
        pkgs.bashNonInteractive
        coreutils-big
        pkgs.xz
        pkgs.gnutar
      ]
      ''
        # Only what ./unpack-bootstrap-files.sh runs.
        find bin -type f -o -type l | grep -vE '^bin/(bash|sh|mkdir|ln|chmod|xz|tar)$' | xargs rm -f
        rm -rf include share lib/*.a lib/pkgconfig libexec
      '';

  bootstrap-tools =
    tar-all "bootstrap-tools.tar.xz"
      (with pkgs; [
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
        xz.dev
        gzip
        bzip2
        bzip2.dev
        unzip
        # wcurl is a script for the build platform when cross-compiling.
        (curlMinimal.overrideAttrs (old: {
          postFixup = (old.postFixup or "") + "rm -f $bin/bin/wcurl";
        }))
        expand-response-params
        llvmPackages.clang-unwrapped
        llvmPackages.clang-unwrapped.lib
        llvmPackages.lld
        llvmPackages.llvm
        llvmPackages.compiler-rt
        llvmPackages.libcxx
        llvmPackages.libcxx.dev
        llvmPackages.libunwind
        ohos.libc
        ohos.binary-sign-tool
      ])
      ''
        # Not needed to bootstrap, and large.
        rm -rf share/doc share/man share/info share/locale lib/*.a.debug

        # The names bintools-wrapper looks for. (llvmPackages.bintools-unwrapped
        # has them, but as links into the store, which rsync leaves out.)
        for tool in ar nm objcopy objdump ranlib readelf size strings strip; do
          ln -sf llvm-$tool bin/$tool
        done
        ln -sf ld.lld bin/ld

        # config.sub and config.guess that know HarmonyOS, for stage 0's
        # updateAutotoolsGnuConfigScriptsHook. Not executable, so that they
        # survive the removal of scripts below.
        mkdir -p share/gnu-config
        cp ${pkgs.buildPackages.ohos.gnu-config}/config.{sub,guess} share/gnu-config/
        chmod a-x share/gnu-config/*
      '';

  build = runCommand "build" { } ''
    mkdir -p $out/on-server
    ln -s ${unpack} $out/on-server/unpack.nar.xz
    ln -s ${bootstrap-tools} $out/on-server/bootstrap-tools.tar.xz
  '';
}
