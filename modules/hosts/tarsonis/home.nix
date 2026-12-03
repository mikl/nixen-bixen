/**
  Home manager config for Tarsonis. Just there to select which features we want.
*/
{ self, inputs, ... }:
{
  flake.homeModules.tarsonis =
    { lib, pkgs, ... }:
    {
      imports = [
        inputs.nvf.homeModules.default
        self.homeModules.browsersPwas
        self.homeModules.browsersPicker
        self.homeModules.browsersZen
        self.homeModules.common
        self.homeModules.devAiHomeManager
        self.homeModules.linuxDesktopBasis
        self.homeModules.linuxDesktopDevelop
        self.homeModules.linuxDesktopEmailClient
        self.homeModules.linuxDesktopKDE
        self.homeModules.linuxDesktopSyncthing
        self.homeModules.localdevHomeManager
        self.homeModules.neoVimNVF
      ];

      home.packages = with pkgs; [
        # Apple Studio Display brightness control.
        asdbctl
      ];

      # kscreenlocker 6.8.0 never shows its implicit fingerprint prompt: it only
      # flags fingerprint as usable when availability *changes*, which a working
      # reader never does. Listing it as an explicit authenticator makes it
      # selectable on the lock screen instead. Drop once a release carries
      # upstream commit 0cf75b9 ("pamauthenticators: refactor fingerprint
      # detection"), which only exists on the work/sitter/fingers branch.
      programs.plasma.configFile.kscreenlockerrc.Authenticators.Fingerprint = true;

      # KWallet no longer owns the secret service. The PAM half of that lives
      # in the luksAutoLogin module; this stops Plasma from opening the wallet
      # itself. The old wallet file stays where it is.
      programs.plasma.configFile.kwalletrc.Wallet.Enabled = false;

      # Plasma's portal config sends the Secret portal to KWallet. A file in
      # the user's config dir is loaded after the system one and overrides
      # that single key.
      xdg.configFile."xdg-desktop-portal/kde-portals.conf".text = ''
        [preferred]
        org.freedesktop.impl.portal.Secret=gnome-keyring
      '';

      # One shot on the first login on the new keyring. The export is
      # ~/.local/share/keyring-migration.json, written before this switch and
      # removed here once the items are in the login keyring. A login where
      # GNOME Keyring does not own the bus leaves the file for the next one.
      #
      # Ordered before graphical-session so Plasma's session restore
      # (plasma-restoresession.service is After=graphical-session.target)
      # cannot open a browser until the old safe-storage keys are in place.
      systemd.user.services.gnome-keyring-migrate = {
        Unit = {
          Description = "Import KWallet secret-service items into the login keyring";
          Before = [ "graphical-session.target" ];
        };
        Install.WantedBy = [ "graphical-session.target" ];
        Service = {
          Type = "oneshot";
          ExecStart = pkgs.writers.writePython3 "gnome-keyring-migrate" {
            libraries = [ pkgs.python3Packages.secretstorage ];
            flakeIgnore = [
              "E501"
              "ISC001"
            ];
          } ''
            import base64
            import json
            import subprocess
            import sys
            import time
            from pathlib import Path

            import secretstorage

            path = Path.home() / ".local/share/keyring-migration.json"
            if not path.exists():
                sys.exit(0)

            deadline = time.time() + 60
            while True:
                try:
                    status = subprocess.check_output(
                        ["busctl", "--user", "status", "org.freedesktop.secrets"],
                        text=True,
                        stderr=subprocess.DEVNULL,
                    )
                except subprocess.CalledProcessError:
                    status = ""
                if "gnome-keyring-daemon" in status:
                    break
                if time.time() > deadline:
                    sys.exit(0)
                time.sleep(1)

            bus = secretstorage.dbus_init()
            collection = secretstorage.get_default_collection(bus)
            deadline = time.time() + 30
            while collection.is_locked():
                if time.time() > deadline:
                    sys.exit(0)
                time.sleep(1)

            failed = False
            for entry in json.loads(path.read_text()):
                try:
                    collection.create_item(
                        entry["label"],
                        entry["attributes"],
                        base64.b64decode(entry["secret"]),
                        replace=True,
                        content_type=entry.get("content_type") or "text/plain",
                    )
                except Exception as err:
                    failed = True
                    print(f"{entry['label']}: {type(err).__name__}", file=sys.stderr)
            if not failed:
                path.unlink()
          '';
        };
      };

      # Mark bulky, re-creatable data as cache so the Restic backup skips it
      # (it runs with --exclude-caches). tmpfiles recreates a tag if an app
      # wipes its directory, and the d lines keep it from failing when the
      # app has not created the directory yet.
      systemd.user.tmpfiles.rules =
        lib.concatMap
          (dir: [
            "d %h/${dir} - - - -"
            "f %h/${dir}/CACHEDIR.TAG - - - - Signature: 8a477f597d28d172789f06886806bc55"
          ])
          [
            # KDE's file search index.
            ".local/share/baloo"
            # Proton Mail Bridge's copy of the mailbox, re-synced from the server.
            ".local/share/protonmail/bridge-v3"
            ".local/share/pnpm/store"
            # Installed games and compiled shaders. Not compatdata, which
            # holds saves for games without Steam Cloud.
            ".local/share/Steam/steamapps/common"
            ".local/share/Steam/steamapps/shadercache"
            ".local/share/Trash"
          ];

      # This value determines the Home Manager release that your configuration is
      # compatible with. This helps avoid breakage when a new Home Manager release
      # introduces backwards incompatible changes.
      #
      # You should not change this value, even if you update Home Manager. If you do
      # want to update the value, then make sure to first check the Home Manager
      # release notes.
      home.stateVersion = "25.11"; # Please read the comment before changing.
    };
}
