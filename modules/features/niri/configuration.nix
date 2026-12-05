/**
  Niri (scrollable-tiling Wayland compositor) as the graphical session.

  This module stands on its own. It declares the desktop plumbing that a bare compositor does not bring along
  but that `services.desktopManager.plasma6` used to supply as a side effect.

  The login manager is a separate concern:
  `services.displayManager.plasma-login-manager` is an independent module and
  stays enabled. See modules/features/luks-auto-login for why it
  cannot be swapped for greetd.
*/
{ inputs, ... }:
{
  flake.nixosModules.niriConfiguration =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      luciole = inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default;
    in
    {
      imports = [ inputs.luciole.nixosModules.default ];

      programs.niri = {
        enable = true;

        # Nautilus would only be here to back the GNOME portal's file chooser,
        # and it brings Apache along through gnome-user-share. Luciole answers
        # the file chooser instead (below). Everything else stays on the GNOME
        # portal, the only backend that can screencast under niri.
        useNautilus = false;
      };

      # Luciole, Noctalia's file manager. Its Trash and remote locations
      # (SFTP, SMB, WebDAV) go through GVfs.
      programs.luciole = {
        enable = true;
        package = luciole;
      };
      services.gvfs.enable = lib.mkDefault true;

      # Luciole also answers other apps' Open and Save dialogs. Its module
      # only installs the package, so register the portal backend here and
      # put it ahead of the GTK one the niri module picks without Nautilus.
      xdg.portal = {
        extraPortals = [ luciole ];
        config.niri."org.freedesktop.impl.portal.FileChooser" = lib.mkForce "luciole;gtk";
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

      # Breeze and the KDE platform theme for Qt apps outside Plasma, so
      # Gwenview/Kompare/Okular look the way they do in the Plasma session.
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

        # Archive tools for the shell. Luciole handles archives itself, but
        # needs a system 7-Zip for encrypted 7z.
        p7zip
        unrar # unfreeRedistributable; allowUnfree is on in common/nixos.nix
        unzip
        zip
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

      # Removable media in the file manager, and the userspace mounts behind it.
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
