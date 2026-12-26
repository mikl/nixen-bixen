/**
  Local development config for nix-darwin
*/
{ ... }:
{
  flake.darwinModules.localdev =
    { ... }:
    {
      # Prebuilt devenv, from the upstream flake (see flake.nix). Determinate
      # Nix owns nix.conf, so this goes in nix.custom.conf via its module.
      determinateNix.customSettings = {
        extra-substituters = [ "https://devenv.cachix.org" ];
        extra-trusted-public-keys = [
          "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
        ];
      };
    };
}
