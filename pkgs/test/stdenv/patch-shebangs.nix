{
  lib,
  stdenv,
  pkgs,
}:

# since the tests are using a early stdenv, the stdenv will have dontPatchShebangs=1, so it has to be unset
# https://github.com/NixOS/nixpkgs/blob/768a982bfc9d29a6bd3beb963ed4b054451ce3d0/pkgs/stdenv/linux/default.nix#L148-L153

# strictDeps has to be disabled because the shell isn't in buildInputs

let
  earlyBash =
    stdenv.__bootPackages.stdenv.__bootPackages.bashNonInteractive or pkgs.bashNonInteractive;
  earlyCoreutils = stdenv.__bootPackages.stdenv.__bootPackages.coreutils or pkgs.coreutils;
  earlyDiffutils = stdenv.__bootPackages.stdenv.__bootPackages.diffutils or pkgs.diffutils;
  earlyFindutils = stdenv.__bootPackages.stdenv.__bootPackages.findutils or pkgs.findutils;
  earlySed = stdenv.__bootPackages.stdenv.__bootPackages.gnused or pkgs.gnused;

  nativeOHOS = stdenv.hostPlatform.isOHOS && stdenv.buildPlatform.isOHOS;
  # patchShebangs finds Bash on initialPath. On OHOS, stdenv.shell is the build wrapper.
  initialTool =
    name:
    lib.findFirst (
      pkg: lib.getName pkg == name
    ) (throw "${name} is missing from initialPath") stdenv.initialPath;
  ohosBash = "${initialTool "bash"}/bin/bash";
  firstLineIs = line: "head -n 1 $out/bin/test | grep -Fxq ${lib.escapeShellArg line}";
  patchedBashAssertion =
    if nativeOHOS then
      firstLineIs "#!/usr/bin/env ${ohosBash}"
    else
      "grep '^#!${stdenv.shell}' $out/bin/test > /dev/null";
  wrappedAssertion = interp: args: ''
    diff -u <(printf '%s\n' '#!/bin/sh' "exec '${interp}' '${args}' '$out/bin/.test-ohos-shebang' \"\$@\"") "$out/bin/test" &&
    diff -u <(printf '%s\n' ${lib.escapeShellArg "#!${interp} ${args}"} 'echo -n hello') "$out/bin/.test-ohos-shebang"
  '';

  tests = {
    bad-shebang = stdenv.mkDerivation {
      name = "bad-shebang";
      strictDeps = false;
      dontUnpack = true;
      installPhase = ''
        mkdir -p $out/bin
        echo "#!/bin/bash" > $out/bin/test
        echo "echo -n hello" >> $out/bin/test
        chmod +x $out/bin/test
        dontPatchShebangs=
      '';
      passthru = {
        assertion = patchedBashAssertion;
      };
    };

    ignores-nix-store = stdenv.mkDerivation {
      name = "ignores-nix-store";
      strictDeps = false;
      dontUnpack = true;
      installPhase = ''
        mkdir -p $out/bin
        echo "#!$NIX_STORE/path/to/bash" > $out/bin/test
        echo "echo -n hello" >> $out/bin/test
        chmod +x $out/bin/test
        dontPatchShebangs=
      '';
      passthru = {
        assertion = "grep \"^#!$NIX_STORE/path/to/bash\" $out/bin/test > /dev/null";
      };
    };

    updates-nix-store = stdenv.mkDerivation {
      name = "updates-nix-store";
      strictDeps = false;
      dontUnpack = true;
      installPhase = ''
        mkdir -p $out/bin
        echo "#!$NIX_STORE/path/to/bash" > $out/bin/test
        echo "echo -n hello" >> $out/bin/test
        chmod +x $out/bin/test
        patchShebangs --update $out/bin/test
        dontPatchShebangs=1
      '';
      passthru = {
        assertion = patchedBashAssertion;
      };
    };

    split-string = stdenv.mkDerivation {
      name = "split-string";
      strictDeps = false;
      dontUnpack = true;
      installPhase = ''
        mkdir -p $out/bin
        echo "#!/usr/bin/env -S bash --posix" > $out/bin/test
        echo "echo -n hello" >> $out/bin/test
        chmod +x $out/bin/test
        dontPatchShebangs=
      '';
      passthru = {
        assertion =
          if nativeOHOS then
            wrappedAssertion "${initialTool "coreutils"}/bin/env" "-S ${ohosBash} --posix"
          else
            "grep -v '^#!${pkgs.coreutils}/bin/env -S ${stdenv.shell} --posix' $out/bin/test > /dev/null";
      };
    };

    without-trailing-newline = stdenv.mkDerivation {
      name = "without-trailing-newline";
      strictDeps = false;
      dontUnpack = true;
      installPhase = ''
        mkdir -p $out/bin
        printf "#!/bin/bash" > $out/bin/test
        chmod +x $out/bin/test
        dontPatchShebangs=
      '';
      passthru = {
        assertion = patchedBashAssertion;
      };
    };

    dont-patch-builtins = stdenv.mkDerivation {
      name = "dont-patch-builtins";
      strictDeps = false;
      dontUnpack = true;
      installPhase = ''
        mkdir -p $out/bin
        echo "#!/usr/bin/builtin" > $out/bin/test
        chmod +x $out/bin/test
        dontPatchShebangs=
      '';
      passthru = {
        assertion = "grep '^#!/usr/bin/builtin' $out/bin/test > /dev/null";
      };
    };

    read-only-script =
      (derivation {
        name = "read-only-script";
        system = stdenv.buildPlatform.system;
        builder = lib.getExe earlyBash;
        initialPath = [
          earlyBash
          earlyCoreutils
          earlyDiffutils
          earlyFindutils
          earlySed
        ];
        strictDeps = false;
        args = [
          "-c"
          ''
            set -euo pipefail
            . ${../../stdenv/generic/setup.sh}
            . ${../../build-support/setup-hooks/patch-shebangs.sh}
            mkdir -p $out/bin
            echo "#!/bin/bash" > $out/bin/test
            echo "echo -n hello" >> $out/bin/test
            chmod 555 $out/bin/test
            patchShebangs $out/bin/test
          ''
        ];
        assertion = "grep '^#!${lib.getExe earlyBash}' $out/bin/test > /dev/null";
      })
      // {
        meta = { };
      };

    preserves-read-only =
      (derivation {
        name = "preserves-read-only";
        system = stdenv.buildPlatform.system;
        builder = lib.getExe earlyBash;
        initialPath = [
          earlyBash
          earlyCoreutils
          earlyFindutils
          earlySed
        ];
        strictDeps = false;
        args = [
          "-c"
          ''
            set -euo pipefail
            . ${../../stdenv/generic/setup.sh}
            . ${../../build-support/setup-hooks/patch-shebangs.sh}
            mkdir -p $out/bin
            echo "#!/bin/bash" > $out/bin/test
            echo "echo -n hello" >> $out/bin/test
            chmod 555 $out/bin/test
            original_perms=$(stat -c %a $out/bin/test)
            patchShebangs $out/bin/test
            new_perms=$(stat -c %a $out/bin/test)
            if ! [ "$original_perms" = "$new_perms" ]; then
              echo "Permissions changed from $original_perms to $new_perms"
              exit 1
            fi
          ''
        ];
        assertion = "grep '^#!${lib.getExe earlyBash}' $out/bin/test > /dev/null";
      })
      // {
        meta = { };
      };

    # Preserve times, see: https://github.com/NixOS/nixpkgs/pull/33281
    preserves-timestamp =
      (derivation {
        name = "preserves-timestamp";
        system = stdenv.buildPlatform.system;
        builder = lib.getExe earlyBash;
        initialPath = [
          earlyBash
          earlyCoreutils
          earlyDiffutils
          earlyFindutils
          earlySed
        ];
        strictDeps = false;
        args = [
          "-c"
          ''
            set -euo pipefail
            . ${../../stdenv/generic/setup.sh}
            . ${../../build-support/setup-hooks/patch-shebangs.sh}
            mkdir -p $out/bin
            echo "#!/bin/bash" > $out/bin/test
            echo "echo -n hello" >> $out/bin/test
            chmod +x $out/bin/test
            # Set a specific timestamp (2000-01-01 00:00:00)
            touch -t 200001010000 $out/bin/test
            original_timestamp=$(stat -c %Y $out/bin/test)
            patchShebangs $out/bin/test
            new_timestamp=$(stat -c %Y $out/bin/test)
            if ! [ "$original_timestamp" = "$new_timestamp" ]; then
              echo "Timestamp changed from $original_timestamp to $new_timestamp"
              exit 1
            fi
          ''
        ];
        assertion = "grep '^#!${lib.getExe earlyBash}' $out/bin/test > /dev/null";
      })
      // {
        meta = { };
      };

    preserves-binary-data =
      (derivation {
        name = "preserves-binary-data";
        system = stdenv.buildPlatform.system;
        builder = lib.getExe earlyBash;
        initialPath = [
          earlyBash
          earlyCoreutils
          earlyDiffutils
          earlyFindutils
          earlySed
        ];
        strictDeps = false;
        args = [
          "-c"
          ''
            set -euo pipefail
            . ${../../stdenv/generic/setup.sh}
            . ${../../build-support/setup-hooks/patch-shebangs.sh}
            mkdir -p $out/bin
            # Create a script with binary data after the shebang
            echo "#!/bin/bash" > $out/bin/test
            echo "echo 'script start'" >> $out/bin/test
            # Add some binary data (null bytes and other non-printable chars)
            printf '\x00\x01\x02\xff\xfe' >> $out/bin/test
            echo >> $out/bin/test
            echo "echo 'script end'" >> $out/bin/test
            chmod +x $out/bin/test
            patchShebangs $out/bin/test
            # Verify binary data is still present by checking file size and content
            if ! printf '\x00\x01\x02\xff\xfe' | cmp -s - <(sed -n '3p' $out/bin/test | tr -d '\n'); then
              echo "Binary data corrupted during patching"
              exit 1
            fi
          ''
        ];
        assertion = "grep '^#!${lib.getExe earlyBash}' $out/bin/test > /dev/null";
      })
      // {
        meta = { };
      };
  }
  // lib.optionalAttrs nativeOHOS {
    bash-posix = stdenv.mkDerivation {
      name = "bash-posix";
      strictDeps = false;
      dontUnpack = true;
      installPhase = ''
        mkdir -p $out/bin
        printf '%s\n' '#!/bin/bash --posix' 'echo -n hello' > $out/bin/test
        chmod +x $out/bin/test
        dontPatchShebangs=
      '';
      passthru.assertion = wrappedAssertion ohosBash "--posix";
    };
  };
in
stdenv.mkDerivation {
  name = "test-patch-shebangs";
  passthru = tests;
  buildCommand = ''
    validate() {
      local name=$1
      local testout=$2
      local assertion=$3

      echo -n "... $name: " >&2

      local rc=0
      (out=$testout eval "$assertion") || rc=1

      if [ "$rc" -eq 0 ]; then
        echo "yes" >&2
      else
        echo "no" >&2
      fi

      return "$rc"
    }

    echo "checking whether patchShebangs works properly... ">&2

    fail=
    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (_: test: ''
        validate "${test.name}" "${test}" ${lib.escapeShellArg test.assertion} || fail=1
      '') tests
    )}

    if [ "$fail" ]; then
      echo "failed"
      exit 1
    else
      echo "succeeded"
      touch $out
    fi
  '';
}
