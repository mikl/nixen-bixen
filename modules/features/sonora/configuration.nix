/**
  Trust Sonora's binary cache.

  The app is a Rust build, and the stable branch only advances once CI has
  pushed that release, so a switch downloads it. The flake's nixConfig
  carries the same substituter for the switch that first adds it; this is
  what the daemon keeps using after that.
*/
{ ... }:
{
  flake.nixosModules.sonora =
    { ... }:
    {
      nix.settings = {
        extra-substituters = [ "https://sonora.cachix.org" ];
        extra-trusted-public-keys = [
          "sonora.cachix.org-1:qbPeDsvZPbwUWHpQS5Oe0bjz5oHAVscHem+MCzwrc9Q="
        ];
      };
    };
}
