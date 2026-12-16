# Local Docker Development DNS (https://ldddns.arnested.dk), which is not in
# nixpkgs. Built from an upstream release tag; bump `version` and both hashes
# together (set them to lib.fakeHash and copy the hashes the build reports).
{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:
buildGoModule (finalAttrs: {
  pname = "ldddns";
  version = "1.0.445";

  src = fetchFromGitHub {
    owner = "arnested";
    repo = "ldddns";
    tag = "v${finalAttrs.version}";
    hash = "sha256-qnoWLC/yUeqUr4NQ8mUSFCXThSN6gmC+T4xLZIiMR4A=";
  };

  # Drop the patch component from the go directive, so the build never demands
  # a newer Go than nixpkgs ships: upstream bumps it with every Go patch release.
  prePatch = ''
    sed -i -E 's/^(go [0-9]+\.[0-9]+).*$/\1/' go.mod
  '';

  vendorHash = "sha256-Yz0ARUeSrCn8yA8up5ourFrdYiqdlaNrdCXxJFlxmWA=";

  # The tests need /etc/protocols, which the sandbox lacks.
  doCheck = false;

  env.CGO_ENABLED = 0;

  ldflags = [
    "-s"
    "-w"
    "-X main.version=${finalAttrs.version}"
  ];

  postInstall = ''
    mv $out/bin/ldddns.arnested.dk $out/bin/ldddns
  '';

  meta = {
    description = "Local Docker Development DNS";
    homepage = "https://ldddns.arnested.dk";
    license = lib.licenses.mit;
    mainProgram = "ldddns";
    platforms = lib.platforms.linux;
  };
})
