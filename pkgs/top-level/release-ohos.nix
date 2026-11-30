{
  nixpkgsArgs ? {
    config = {
      allowAliases = false;
      allowUnfree = false;
      inHydra = true;
    };
    __allowFileset = false;
  },
}:

let
  lib = import ../../lib;
  nativePkgs = import ../.. (nixpkgsArgs // { system = "aarch64-ohos"; });
  buildPkgs = import ../.. (nixpkgsArgs // { system = "x86_64-linux"; });

  jobs = packages: names: lib.recurseIntoAttrs (lib.genAttrs names (name: lib.hydraJob packages.${name}));

  jobsFor = pkgs: {
    stdenv = lib.recurseIntoAttrs {
      stdenv = lib.hydraJob pkgs.stdenv;
      bootstrapTools = jobs (import ../stdenv/ohos/make-bootstrap-tools.nix { inherit pkgs; }) [
        "build"
        "unpack"
        "bootstrap-tools"
      ];
    };

    nix = lib.hydraJob pkgs.nixVersions.stable;

    homeManagerDeps = jobs pkgs [
      "bashInteractive"
      "bat"
      "direnv"
      "fd"
      "fzf"
      "git"
      "hello"
      "htop"
      "jq"
      "man-db"
      "nix-direnv"
      "nix-zsh-completions"
      "ripgrep"
      "starship"
      "tmux"
      "zsh"
    ];

    tools = jobs pkgs [
      "_7zz"
      "bat"
      "bzip2"
      "cmake"
      "curl"
      "diffutils"
      "eza"
      "fd"
      "file"
      "findutils"
      "fzf"
      "gawk"
      "gh"
      "git"
      "gnugrep"
      "gnupg"
      "gnused"
      "gnutar"
      "gzip"
      "htop"
      "iperf3"
      "jq"
      "lazygit"
      "less"
      "openssh"
      "ripgrep"
      "rsync"
      "tmux"
      "tree"
      "unzip"
      "wget"
      "which"
      "xz"
      "zip"
      "zsh"
      "zstd"
    ];

    toolchains = jobs pkgs [
      "cargo"
      "clang"
      "go"
      "lld"
      "perl"
      "python3"
      "rustc"
    ];
  };
in
jobsFor nativePkgs
// {
  cross = lib.recurseIntoAttrs (jobsFor buildPkgs.pkgsCross.aarch64-ohos);
}
