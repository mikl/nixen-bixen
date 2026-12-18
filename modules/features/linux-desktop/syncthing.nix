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

      # qtutilities 6.24.0 fetches upstream commit 4ab34ad as a .diff, but
      # nixpkgs pins a hash GitHub no longer serves, so the fetch fails and
      # takes syncthingtray down with it. The diff's content is the intended
      # fix; only the pinned hash is stale. Swap in the current hash while
      # nixpkgs still carries the old one.
      services.syncthing.tray.package =
        let
          staleHash = "sha256-w4fD73eiDZMy2iZtDykAAdI0GT4/9PptCxbiQPX5ZP4=";
          isStale = patch: (patch.outputHash or null) == staleHash;
          fixPatch =
            patch:
            if isStale patch then
              pkgs.fetchpatch {
                name = "fix-quick-controls-style-module-name.patch";
                url = "https://github.com/Martchus/qtutilities/commit/4ab34adf6d8ab95cce2c49bf4ee3478eb9981fae.diff";
                hash = "sha256-Sk1ecwlQ69jtEO1rU3oUD9qK2YQ/rPCKzpUg7iROrsk=";
              }
            else
              patch;
        in
        if builtins.any isStale (pkgs.kdePackages.qtutilities.patches or [ ]) then
          let
            # kdePackages copies qt6Packages' members in rather than
            # calling them in its own scope, so fix them there.
            qt6Packages = pkgs.qt6Packages.overrideScope (
              _final: prev: {
                qtutilities = prev.qtutilities.overrideAttrs (old: {
                  patches = map fixPatch old.patches;
                });
              }
            );
          in
          pkgs.syncthingtray.override {
            kdePackages = pkgs.kdePackages // {
              inherit (qt6Packages) qtutilities qtforkawesome;
            };
          }
        else
          pkgs.syncthingtray;
    };
}
