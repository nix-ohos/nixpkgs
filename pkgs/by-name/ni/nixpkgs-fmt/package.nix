{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "nixpkgs-fmt";
  version = "1.3.0";

  src = fetchFromGitHub {
    owner = "nix-community";
    repo = "nixpkgs-fmt";
    rev = "v${finalAttrs.version}";
    hash = "sha256-6Ut4/ix915EoaPCewoG3KhKBA+OaggpDqnx2nvKxEpQ=";
  };

  # libc 0.2.108 predates the OpenHarmony targets.
  ${if stdenv.hostPlatform.isOHOS then "cargoPatches" else null} = [ ./ohos-libc.patch ];

  cargoHash =
    if stdenv.hostPlatform.isOHOS then
      "sha256-fBcs6+HKTrd77q1pbHRa0OiCnxKLsY1DQmoHX0LWi5w="
    else
      "sha256-aookq6n8/dMz+REDwtSghhzcUf66D3O9SKJKx3q7lsI=";

  meta = {
    description = "Nix code formatter for nixpkgs";
    homepage = "https://nix-community.github.io/nixpkgs-fmt";
    license = lib.licenses.asl20;
    maintainers = with lib.maintainers; [ zimbatm ];
    mainProgram = "nixpkgs-fmt";
  };
})
