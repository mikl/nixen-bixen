/**
  Reuse the LUKS passphrase for the Plasma login and the GNOME Keyring unlock.

  systemd in the initrd stashes the passphrase it used to open the root device
  in the kernel keyring under the name “cryptsetup”. That keyring survives the
  switch-root, so with KeyringMode=inherit the login manager still sees it, and
  pam_systemd_loadkey can pull the passphrase out and put it in PAM_AUTHTOK
  during the autologin. pam_gnome_keyring reads PAM_AUTHTOK in its auth phase
  and unlocks the login keyring when the session opens.

  This only works when the LUKS passphrase, the user's login password and the
  login keyring password are all the same string. When they diverge, nothing
  breaks — the keyring simply prompts for its password as usual. An empty
  PAM_AUTHTOK must not reach pam_gnome_keyring, or it creates a keyring with
  a blank password. loadkey is ordered first so that does not happen.

  KWallet stays installed, because Plasma ships it, but its PAM modules are
  turned off. Otherwise pam_kwallet5 starts ksecretd and it takes
  org.freedesktop.secrets ahead of GNOME Keyring. The old wallet file is left
  on disk.

  Note the security trade-off: the machine boots straight into the desktop, so
  the LUKS passphrase becomes the only thing standing between a cold boot and a
  logged-in session. The screen locker still guards a running machine.

  Hosts using this need to pick the user themselves:

      services.displayManager.autoLogin = {
        enable = true;
        user = "someone";
      };

  This is also why the login manager cannot be swapped for a lighter one.
  greetd's autologin (`initial_session`) goes through
  `start_unauthenticated_session` with `authenticate: false`, so it never calls
  pam_authenticate at all — and it answers any PAM prompt with a null response.
  pam_systemd_loadkey and pam_gnome_keyring are both auth-phase modules, so
  under greetd neither would run and the keyring would stay locked. Every other
  lightweight greeter (regreet, tuigreet, noctalia-greeter) is a greetd
  frontend and inherits the same behaviour. plasma-login-manager, by contrast,
  runs a real PAM auth stack for autologin — `plasmalogin-autologin`, patched
  below — and is an independent NixOS module, so it survives
  `services.desktopManager.plasma6` being turned off.

  plasmalogin-autologin sets useDefaultRules = false, so
  `enableGnomeKeyring = true` on that service adds nothing. The auth rule has
  to be written out here. The session phase needs nothing added: the included
  `login` stack already runs pam_gnome_keyring with auto_start, after
  pam_systemd. That order matters. A session rule of our own would sort ahead
  of pam_systemd, start the daemon before /run/user/$UID exists, and use up
  the stashed password; that daemon then dies, the one in `login` has nothing
  left to unlock with, and the next daemon to start (XDG autostart's
  gnome-keyring-secrets) comes up locked.

  Based on https://wiki.nixos.org/wiki/KDE#Unlock_KDE_Wallet_with_LUKS_password
*/
{ ... }:
{
  flake.nixosModules.luksAutoLogin =
    { config, lib, pkgs, ... }:
    {
      services.gnome.gnome-keyring.enable = true;

      # Plasma turns these on. Leave them on and ksecretd owns the secret
      # service even with the wallet disabled in kwalletrc.
      security.pam.services.login.kwallet.enable = lib.mkForce false;
      security.pam.services.kde.kwallet.enable = lib.mkForce false;

      # Without this systemd gives the login manager a fresh session keyring
      # and the passphrase is invisible to it.
      systemd.services.plasmalogin.serviceConfig.KeyringMode = "inherit";

      # The stock autologin auth stack is just pam_nologin + pam_permit, so
      # nothing ever sets PAM_AUTHTOK and the login keyring stays locked.
      # Prepend the two modules that fix that (auto-ordered rules start at
      # 10000, so order 0 and 200 put these first).
      #
      # Deliberately *not* `auth include plasmalogin` as the wiki suggests: that
      # pulls in the full login stack, where pam_fprintd sits at control
      # “sufficient” ahead of the keyring module. With fprintd enabled that
      # would block every boot waiting for a finger swipe, and on success short
      # circuit the stack before the keyring module ever ran.
      security.pam.services.plasmalogin-autologin.rules.auth.systemd_loadkey = {
        order = 0;
        control = "optional";
        modulePath = "${config.systemd.package}/lib/security/pam_systemd_loadkey.so";
      };
      security.pam.services.plasmalogin-autologin.rules.auth.gnome_keyring = {
        order = 200;
        control = "optional";
        modulePath = "${pkgs.gnome-keyring}/lib/security/pam_gnome_keyring.so";
      };
    };
}
