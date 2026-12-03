/**
  Shared basis for all Linux desktop configurations.
*/
{ self, inputs, ... }:
{
  flake.homeModules.linuxDesktopBasis =
    { pkgs, lib, unstable, ... }:
    let
      # Chromium 158 picks its key backend from XDG_CURRENT_DESKTOP, so a
      # Plasma session keeps talking to KWallet unless this flag is on the
      # command line. The desktop files that use a store path have to point
      # at the wrapped binary; a bare command name finds it on PATH.
      # pname stays the upstream name: browsersPicker finds packages with
      # lib.getName, which reads pname before the derivation name.
      withLibsecret =
        pkg: bin:
        pkgs.symlinkJoin {
          name = "${pkg.pname or pkg.name}-gnome-libsecret";
          pname = lib.getName pkg;
          paths = [ pkg ];
          nativeBuildInputs = [ pkgs.makeWrapper ];
          meta = (pkg.meta or { }) // {
            mainProgram = bin;
          };
          postBuild = ''
            wrapProgram "$out/bin/${bin}" \
              --add-flags --password-store=gnome-libsecret
            for desktop in "$out"/share/applications/*.desktop; do
              [ -e "$desktop" ] || continue
              target=$(readlink -f "$desktop")
              rm -f "$desktop"
              cp "$target" "$desktop"
              sed -i "s|${pkg}|$out|g" "$desktop"
            done
          '';
        };
    in
    {
      imports = [
        self.homeModules.unstablePkgs
        self.homeModules.dictionaries
        self.homeModules.ghosttyHomeConfig
        self.homeModules.linuxDesktopTypography
        self.homeModules.linuxDesktopOnePassword
        self.homeModules.luxusShellHomeManager
      ];

      home.packages = with pkgs; [
        aha # For displaying network interfaces in the KDE Info Center.

        jellyfin-desktop
        libreoffice-qt
        obsidian
        tealdeer
        vlc
        wavemon
        wl-clipboard # Wayland clipboard; Neovim prefers wl-copy/wl-paste over xclip on Wayland.
        xclip

        wireguard-tools

        # Browsers.
        # Removed from nixpkgs (unmaintained); unstable still carries it for now.
        (withLibsecret unstable.brave-origin "brave-origin")
        firefox

        # Communication.
        (withLibsecret pkgs.signal-desktop "signal-desktop")
        zapzap # Whatsapp desktop client.
        zulip
        zulip-term

        # Apple Music desktop client. Not in nixpkgs, so it comes from its own
        # flake, which repackages the upstream deb inside an FHS environment.
        inputs.sidra.packages.${pkgs.stdenv.hostPlatform.system}.default
      ];

      programs.neovide.enable = true;
    };
}
