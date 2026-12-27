{
  lib,
  stdenv,
  buildPackages,
  fetchurl,
  pkg-config,
  libuuid,
  gettext,
  texinfo,
  withFuse ? stdenv.hostPlatform.isLinux,
  fuse3,
  shared ? !stdenv.hostPlatform.isStatic,
  e2fsprogs,
  runCommand,
  libarchive,
  bash,
  bashNonInteractive,
}:

stdenv.mkDerivation rec {
  pname = "e2fsprogs";
  version = "1.47.4";

  __structuredAttrs = true;

  src = fetchurl {
    url = "mirror://kernel/linux/kernel/people/tytso/e2fsprogs/v${version}/e2fsprogs-${version}.tar.xz";
    hash = "sha256-/VvziMvb4Aaj07MY2YOylIOCRArMhah/Hn0QhlPo2ws=";
  };

  # fuse2fs adds 14mb of dependencies
  outputs = [
    "bin"
    "dev"
    "out"
    "man"
    "info"
    "scripts"
  ]
  ++ lib.optionals withFuse [ "fuse2fs" ];

  strictDeps = true;

  depsBuildBuild = [ buildPackages.stdenv.cc ];
  nativeBuildInputs = [
    pkg-config
    texinfo
  ];
  buildInputs = [
    libuuid
    gettext
    libarchive
    bash
  ]
  ++ lib.optionals withFuse [ fuse3 ];

  configureFlags = [
    "--with-libarchive=direct"
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    # It seems that the e2fsprogs is one of the few packages that cannot be
    # build with shared and static libs.
    (if shared then "--enable-elf-shlibs" else "--disable-elf-shlibs")
    "--enable-symlink-install"
    "--enable-relative-symlinks"
    "--with-crond-dir=no"
    # fsck, libblkid, libuuid and uuidd are in util-linux-ng (the "libuuid" dependency)
    "--disable-fsck"
    "--disable-libblkid"
    "--disable-libuuid"
    "--disable-uuidd"
  ]
  ++ lib.optionals (!stdenv.hostPlatform.isLinux) [
    "--enable-libuuid"
    "--disable-e2initrd-helper"
  ]
  ++ lib.optionals stdenv.hostPlatform.isOHOS [
    # HarmonyOS apps cannot make hard links.
    "--enable-symlink-build"
    "--enable-symlink-install"
    "--enable-relative-symlinks"
  ];

  ${if stdenv.hostPlatform.isOHOS then "postPatch" else null} = ''
    # HarmonyOS denies FS_IOC_FIEMAP with EACCES, and its libc headers lack
    # SEEK_DATA, so copy files whole when the extent map is unavailable.
    substituteInPlace misc/create_inode.c \
      --replace-fail '(errno == EOPNOTSUPP || errno == ENOTTY)' '(errno == EOPNOTSUPP || errno == ENOTTY || errno == EACCES)'
    # Scripts run directly get the system /bin/sh, which mishandles command
    # substitutions inside $(( )); run the test drivers with bash.
    substituteInPlace tests/Makefile.in \
      --replace-fail '"#!/bin/sh" > test_one' '"#!${stdenv.shell}" > test_one' \
      --replace-fail '"#!/bin/sh" > test_script' '"#!${stdenv.shell}" > test_script'
    # Apps cannot write /tmp, where tmpfile() creates its file; the bad
    # block lists fit in memory.
    substituteInPlace lib/ext2fs/tst_badblocks.c \
      --replace-fail 'f = tmpfile();' 'f = fmemopen(NULL, 65536, "w+");'
    # The app file system caps files below the test's 4 TiB image.
    substituteInPlace tests/m_hugefile/script \
      --replace-fail '"$os" = "FreeBSD" ]' '"$os" = "FreeBSD" -o "$os" = "HarmonyOS" ]'
    # The fallback tar writer stores ids as 7 octal digits, too few for app
    # uids; GNU tar, which the misspelt check never finds, stores them whole.
    # GNU tar only clamps newer times, so the image must not take its times
    # from SOURCE_DATE_EPOCH.
    substituteInPlace tests/m_rootgnutar/script \
      --replace-fail 'type ztar' 'type tar' \
      --replace-fail 'test_description="create fs image from GNU tarball"' \
                     'test_description="create fs image from GNU tarball"; unset SOURCE_DATE_EPOCH'
  '';

  nativeCheckInputs = [ buildPackages.perl ];
  doCheck = true;

  postInstall = ''
    # avoid cycle between outputs
    if [ -f $out/lib/${pname}/e2scrub_all_cron ]; then
      mv $out/lib/${pname}/e2scrub_all_cron $bin/bin/
    fi

    moveToOutput bin/mk_cmds "$scripts"
    moveToOutput bin/compile_et "$scripts"
    moveToOutput sbin/e2scrub "$scripts"
    moveToOutput sbin/e2scrub_all "$scripts"
  ''
  + lib.optionalString withFuse ''
    mkdir -p $fuse2fs/bin
    mv $bin/bin/fuse2fs $fuse2fs/bin/fuse2fs
  '';

  enableParallelBuilding = true;

  # non-glibc gettext has issues with this
  outputChecks = lib.optionalAttrs stdenv.hostPlatform.isGnu {
    bin.disallowedRequisites = [
      bash
      bashNonInteractive
    ];
    out.disallowedRequisites = [
      bash
      bashNonInteractive
    ];
  };

  passthru.tests = {
    simple-filesystem = runCommand "e2fsprogs-create-fs" { } ''
      mkdir -p $out
      truncate -s10M $out/disc
      ${e2fsprogs}/bin/mkfs.ext4 $out/disc | tee $out/success
      ${e2fsprogs}/bin/e2fsck -n $out/disc | tee $out/success
      [ -e $out/success ]
    '';
  };

  meta = {
    homepage = "https://e2fsprogs.sourceforge.net/";
    changelog = "https://e2fsprogs.sourceforge.net/e2fsprogs-release.html#${version}";
    description = "Tools for creating and checking ext2/ext3/ext4 filesystems";
    license = with lib.licenses; [
      gpl2Plus
      lgpl2Plus # lib/ext2fs, lib/e2p
      bsd3 # lib/uuid
      mit # lib/et, lib/ss
    ];
    platforms = lib.platforms.unix;
    maintainers = with lib.maintainers; [ usertam ];
  };
}
