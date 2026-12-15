/**
  Syncthing plus its tray icon, for hosts with a graphical session.

  The service itself is syncthing/home.nix; all this adds is the tray, which
  needs a status-notifier host to dock into and so has nowhere to go on a
  headless machine.
*/
{ self, ... }:
{
  flake.homeModules.linuxDesktopSyncthing =
    { pkgs, ... }:
    {
      imports = [
        self.homeModules.syncthingHomeManager
      ];

      services.syncthing.tray.enable = true;

      # 2.1.7's ConnectionTests::testConnection fails against the current
      # Syncthing. nixpkgs fixed it with 2.1.10 (NixOS/nixpkgs#602766);
      # the version guard drops this once that reaches our nixpkgs.
      services.syncthing.tray.package =
        if pkgs.syncthingtray.version == "2.1.7" then
          pkgs.syncthingtray.overrideAttrs { doCheck = false; }
        else
          pkgs.syncthingtray;
    };
}
