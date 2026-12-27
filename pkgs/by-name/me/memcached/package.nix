{
  lib,
  stdenv,
  fetchurl,
  cyrus_sasl,
  libevent,
  nixosTests,
}:

stdenv.mkDerivation (finalAttrs: {
  version = "1.6.45";
  pname = "memcached";

  src = fetchurl {
    url = "https://memcached.org/files/memcached-${finalAttrs.version}.tar.gz";
    sha256 = "sha256-02LGTm2NUocVNQHqv3yFtKdhQy+/U/XXsIXQuxZTwd0=";
  };

  configureFlags = [
    "ac_cv_c_endian=${if stdenv.hostPlatform.isBigEndian then "big" else "little"}"
  ];

  buildInputs = [
    cyrus_sasl
    libevent
  ];

  # The fortified umask of the HarmonyOS libc rejects bits above 0777.
  ${if stdenv.hostPlatform.isOHOS then "postPatch" else null} = ''
    substituteInPlace restart.c \
      --replace-fail 'umask(~(S_IRUSR | S_IWUSR))' 'umask(~(S_IRUSR | S_IWUSR) & 0777)'
    substituteInPlace memcached.c \
      --replace-fail 'umask( ~(access_mask&0777))' 'umask(~access_mask & 0777)'
  '';

  env.NIX_CFLAGS_COMPILE = toString (
    [ "-Wno-error=deprecated-declarations" ] ++ lib.optional stdenv.hostPlatform.isDarwin "-Wno-error"
  );

  meta = {
    description = "Distributed memory object caching system";
    homepage = "http://memcached.org/";
    license = lib.licenses.bsd3;
    maintainers = [ ];
    platforms = lib.platforms.linux ++ lib.platforms.darwin ++ lib.platforms.ohos;
    mainProgram = "memcached";
  };
  passthru.tests = {
    smoke-tests = nixosTests.memcached;
  };
})
