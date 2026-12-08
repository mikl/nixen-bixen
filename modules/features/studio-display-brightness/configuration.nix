/**
  The system half of studioDisplayBrightness (see home.nix next to this).

  asdbctl talks to the Studio Display's hidraw node, which is root-only
  without the uaccess rule the package ships.
*/
{ ... }:
{
  flake.nixosModules.studioDisplayBrightness =
    { pkgs, ... }:
    {
      services.udev.packages = [ pkgs.asdbctl ];
    };
}
