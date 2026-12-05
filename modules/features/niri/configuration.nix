/**
  Niri (scrollable-tiling Wayland compositor) as the graphical session.

  This module stands on its own. It points the FileChooser portal at KDE, and
  declares the desktop plumbing that a bare compositor does not bring along
  but that `services.desktopManager.plasma6` used to supply as a side effect.

  The login manager is a separate concern:
  `services.displayManager.plasma-login-manager` is an independent module and
  stays enabled. See modules/features/luks-auto-login for why it
  cannot be swapped for greetd.
*/
{ ... }:
{
  flake.nixosModules.niriConfiguration =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      programs.niri = {
        enable = true;

        # Nautilus is only pulled in to back the GNOME file-chooser portal.
        # We point FileChooser at the KDE backend below instead.
        useNautilus = false;
      };

      # programs.niri already sends the Secret portal to gnome-keyring, and
      # luksAutoLogin unlocks the login keyring from the LUKS passphrase. Noctalia
      # is a libsecret client, so its saved credentials land there too.
      #
      # Noctalia's lock screen drives the fingerprint reader itself over
      # D-Bus, and sends a typed password through PAM separately. Its PAM
      # service is fixed at build time and defaults to "login", which has
      # pam_fprintd at "sufficient" ahead of pam_unix. While Noctalia holds
      # the reader, pam_fprintd fails fast; once the reader has dropped out
      # (it gets re-enumerated on every resume, see
      # framework-fingerprint-resume-fix), Noctalia's own session is gone and
      # pam_fprintd sits out its 30-second wait for a finger before the
      # password is even looked at. So build Noctalia against a service of
      # its own that leaves fingerprints to Noctalia.
      nixpkgs.overlays = [
        (final: prev: {
          noctalia = prev.noctalia.overrideAttrs (old: {
            mesonFlags = (old.mesonFlags or [ ]) ++ [ "-Dpam_service=noctalia-lock" ];
          });
        })
      ];

      security.pam.services.noctalia-lock = {
        fprintAuth = false;
        # Same as "login": unlock the keyring on a password unlock.
        enableGnomeKeyring = true;
      };

      xdg.portal = {
        extraPortals = [ pkgs.kdePackages.xdg-desktop-portal-kde ];

        # `default` deliberately stays at the module's ["gnome" "gtk"]:
        # xdg-desktop-portal-gnome is the only backend that can screencast
        # under niri (niri implements Mutter's ScreenCast D-Bus API for it),
        # and xdg-desktop-portal-kde's equivalent talks to KWin.
        config.niri."org.freedesktop.impl.portal.FileChooser" = lib.mkForce "kde";
      };

      # Breeze and the KDE platform theme for Qt apps outside Plasma, so
      # Dolphin/Kate/Okular look the way they do in the Plasma session.
      # Deliberately no `qt.style`: that sets QT_STYLE_OVERRIDE system-wide,
      # which would also override whatever widget style System Settings has
      # been told to use in the Plasma session. plasma-integration picks the
      # style up from kdeglobals on its own.
      qt = {
        enable = true;
        platformTheme = "kde";
      };

      environment.systemPackages = with pkgs; [
        kdePackages.breeze # breeze_cursors, the theme niri/home.nix asks for
        xwayland-satellite # niri spawns this on demand for X11 clients
      ];

      # Noctalia v5 drives external-monitor brightness over DDC/CI via ddcutil,
      # which needs /dev/i2c-*. This module loads i2c-dev and ships udev rules
      # granting access to locally seated users, so no group juggling is needed.
      hardware.i2c.enable = true;

      # The three D-Bus services Noctalia's bar talks to: src/dbus/upower for
      # the battery widget, src/dbus/power/power_profiles_service.cpp for the
      # power-profile widget, src/dbus/accounts for the user name and avatar.
      # Nothing in `programs.niri` pulls these in — plasma6 did.
      services.accounts-daemon.enable = lib.mkDefault true;
      services.power-profiles-daemon.enable = lib.mkDefault true;
      services.upower.enable = lib.mkDefault true;

      # Removable media in Dolphin, and the userspace mounts behind it.
      services.udisks2.enable = lib.mkDefault true;
      programs.fuse.enable = lib.mkDefault true;

      # speech-dispatcher exists here only to give Orca a voice, and Orca is
      # gone. `services.graphical-desktop` turns it on at `mkDefault true`, so a
      # plain definition is enough to override it. Guarded on orca because
      # `services.orca` sets it with a plain definition, which would conflict.
      services.speechd.enable = lib.mkIf (!config.services.orca.enable) false;

      # GTK apps need the SVG loader to render scalable icons; without it the
      # hicolor/scalable trees that basis.nix goes out of its way to index are
      # unreadable.
      programs.gdk-pixbuf.modulePackages = [ pkgs.librsvg ];

      # Graphical passphrase prompt for ssh-add and git over SSH, as plasma6 had.
      programs.ssh.askPassword = lib.mkDefault "${pkgs.kdePackages.ksshaskpass.out}/bin/ksshaskpass";

    };
}
