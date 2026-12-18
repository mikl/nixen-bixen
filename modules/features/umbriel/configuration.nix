/**
  Umbriel as a third graphical session, next to niri and Hyprland, on trial.

  Umbriel is Noctalia's own compositor (wlroots and SceneFX), with a
  scrolling layout like niri's and colour management like Hyprland's. It is
  here to see whether it can replace Hyprland, whose scrolling layout does
  not scroll to a window that `focus_on_active` sends you to
  (hyprwm/Hyprland#15398).

  Like hyprlandConfiguration, this only adds what is specific to Umbriel.
  The rest of the desktop plumbing (Luciole, Noctalia's PAM service and
  D-Bus services, Qt theming, udisks and the rest) lives in
  niriConfiguration, which a host must import as well.

  Xwayland needs nothing here: the package puts it on Umbriel's own PATH.
*/
{ ... }:
{
  flake.nixosModules.umbrielConfiguration =
    { lib, ... }:
    {
      programs.umbriel.enable = true;

      # As under Hyprland: defining any umbriel portal key writes
      # /etc/xdg/xdg-desktop-portal/umbriel-portals.conf, which replaces the
      # one xdg-desktop-portal-umbriel ships, so its defaults are restated.
      # The packaged file already sends the file chooser to Luciole; secrets
      # go to gnome-keyring, which it leaves out.
      xdg.portal.config.umbriel = {
        default = [
          "umbriel"
          "gtk"
        ];
        "org.freedesktop.impl.portal.FileChooser" = lib.mkForce "luciole;gtk";
        "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
      };
    };
}
