{
  lib,
  stdenv,
  fetchurl,
  autoreconfHook,
  pkg-config,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "openpam";
  version = "20230627";

  src = fetchurl {
    url = "mirror://sourceforge/openpam/openpam/Ximenia/openpam-${finalAttrs.version}.tar.gz";
    hash = "sha256-DZrI9bVaYkH1Bz8T7/HpVGFCLEWsGjBEXX4QaOkdtP0=";
  };

  strictDeps = true;

  nativeBuildInputs = [
    autoreconfHook
    pkg-config
  ];

  __structuredAttrs = true;

  meta = {
    homepage = "https://www.openpam.org";
    description = "Open source PAM library that focuses on simplicity, correctness, and cleanliness";
    platforms = lib.platforms.unix;
    maintainers = [ ];
    license = lib.licenses.bsd3;
  };
}
// lib.optionalAttrs stdenv.hostPlatform.isOHOS {
  # OHOS declares its stdio buffer purge function as __fpurge.
  # Keep the source older than the prebuilt manpage so make install does not need perl.
  postPatch = ''
    substituteInPlace lib/libpam/openpam_ttyconv.c \
      --replace-fail '#include <stdio.h>' '#include <stdio.h>
    #include <stdio_ext.h>' \
      --replace-fail 'fpurge(stdin);' '__fpurge(stdin);'
    touch -r doc/man/openpam_ttyconv.3 lib/libpam/openpam_ttyconv.c
  '';
})
