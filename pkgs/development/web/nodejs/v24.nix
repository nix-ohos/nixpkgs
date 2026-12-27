{
  lib,
  stdenv,
  pinTolibcxx20 ? stdenv.hostPlatform.isDarwin, # libcxx21 makes FD tracking unreliable on Darwin
  buildPackages,
  callPackage,
  fetchpatch2,
  ...
}@args:

let
  buildNodejs = callPackage ./nodejs.nix (
    args
    // lib.optionalAttrs pinTolibcxx20 {
      stdenv = buildPackages.llvmPackages_20.libcxxStdenv;
    }
  );

  gypPatches =
    if stdenv.buildPlatform.isDarwin then
      [
        ./gyp-patches-set-fallback-value-for-CLT-darwin.patch
      ]
    else
      [ ];
in
buildNodejs {
  version = "24.22.3";
  sha256 = "48ca3aa8a9b02133356922ef4fc80200e00598c80a4ef446f7c39a459222593d";
  patches =
    (lib.optional (!(stdenv.hostPlatform.emulatorAvailable buildPackages)) (fetchpatch2 {
      url = "https://raw.githubusercontent.com/buildroot/buildroot/2f0c31bffdb59fb224387e35134a6d5e09a81d57/package/nodejs/nodejs-src/0003-include-obj-name-in-shared-intermediate.patch";
      hash = "sha256-3g4aS+NmmUYNOYRNc6UMJKYoaTlpP5Knt9UHegx+o0Y=";
    }))
    ++ lib.optionals (stdenv.hostPlatform != stdenv.buildPlatform && stdenv.hostPlatform.isFreeBSD) [
      # This patch is concerning.
      # https://github.com/nodejs/node/issues/54576
      # It is only supposed to affect clang >= 17, but I'm seeing it on clang 19.
      # I'm keeping the predicate for this patch pretty strict out of caution,
      # so if you see the error it's supposed to prevent, feel free to loosen it.
      (fetchpatch2 {
        url = "https://raw.githubusercontent.com/rubyjs/libv8-node/62476a398d4c9c1a670240a3b070d69544be3761/patch/v8-no-assert-trivially-copyable.patch";
        hash = "sha256-hSTLljmVzYmc3WAVeRq9EPYluXGXFeWVXkykufGQPVw=";
      })
    ]
    ++ [
      ./configure-armv6-vfpv2.patch
      ./node-npm-build-npm-package-logic.patch
      ./use-correct-env-in-tests.patch
      ./bin-sh-node-run-v22.patch
      ./use-nix-codesign.patch
    ]
    ++ gypPatches
    ++ lib.optionals (!stdenv.buildPlatform.isDarwin) [
      # test-icu-env is failing without the reverts
      (fetchpatch2 {
        url = "https://github.com/nodejs/node/commit/869d0cbca3b0b5e594b3254869a34d549664e089.patch?full_index=1";
        hash = "sha256-BBBShQwU20TSY8GtPehQ9i3AH4ZKUGIr8O0bRsgrpNo=";
        revert = true;
      })
    ]
    ++ lib.optionals stdenv.hostPlatform.is32bit [
      # see: https://github.com/nodejs/node/issues/58458
      ./v24-32bit.patch
    ]
    ++ lib.optionals stdenv.hostPlatform.isOHOS [
      # Node uses its own copy of libuv on HarmonyOS. Fall back to fstat for
      # sockets, on which the kernel fails statx with EBADF, and to chmod when
      # fchmod fails on a socket, describe the current user from the
      # environment, since apps have no passwd entry, and detect disconnects
      # for uv_poll from EPOLLHUP or a peek at the socket, since the kernel
      # never reports EPOLLRDHUP.
      ./ohos-libuv.patch
      # With libc++ 21, V8's std::hash for every type it can hash replaces
      # std::hash<int> only in the files that include it, so unordered
      # containers of ints lose their entries (the inspector's, for one).
      # Darwin is pinned to libc++ 20 above, likely for the same reason;
      # HarmonyOS has only libc++ 21.
      ./v8-libcxx21-std-hash.patch
      # The fortified umask of the HarmonyOS libc aborts on bits above 0777.
      ./ohos-umask.patch
    ];
}
