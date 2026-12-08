/**
  Hyprland as a second graphical session alongside niri.

  This module only adds what is specific to Hyprland. The rest of the
  desktop plumbing (Luciole, Noctalia's PAM service and D-Bus services, Qt
  theming, udisks and the rest) lives in niriConfiguration, which a host
  must import as well. Both sessions then show up in the login manager.

  The reason Hyprland is here at all: niri has no colour management, so on a
  wide-gamut panel such as the ASUS ProArt PA32QCV it sends sRGB values
  unconverted and everything looks oversaturated. Hyprland can be told a
  monitor's primaries (`cm` in hl.monitor) and maps sRGB content into them.
*/
{ ... }:
{
  flake.nixosModules.hyprlandConfiguration =
    { lib, ... }:
    {
      programs.hyprland.enable = true;

      # Defining any hyprland portal key writes /etc/xdg/xdg-desktop-portal/
      # hyprland-portals.conf, which replaces the one xdg-desktop-portal-
      # hyprland ships, so its defaults have to be restated here. Otherwise
      # it is the same as under niri: Luciole answers Open and Save dialogs
      # (its portal is registered by niriConfiguration), and secrets go to
      # gnome-keyring.
      xdg.portal.config.hyprland = {
        default = [
          "hyprland"
          "gtk"
        ];
        "org.freedesktop.impl.portal.FileChooser" = lib.mkForce "luciole;gtk";
        "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
      };
    };
}
