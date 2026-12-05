/**
  Software development tools.
*/
{ self, inputs, ... }:
{
  flake.homeModules.linuxDesktopDevelop =
    { pkgs, lib, unstable, ... }:
    let
      # See linuxDesktopBasis. Chromium and Vivaldi are launched by name, so
      # wrapping the binary is enough; the desktop files do not use a store path.
      # pname stays the upstream name so browsersPicker can still find them.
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
          '';
        };
    in
    {
      imports = [ self.homeModules.unstablePkgs ];

      home.packages = with pkgs; [
        # TODO: lagoon CLI
        _1password-cli
        dive
        docker-buildx
        docker-client
        docker-compose
        inkscape
        sourcegit
        svgo
        unstable.zed-editor

        # Zed’s Delta. Proprietary, packaged in its own flake.
        inputs.zed-delta.packages.${pkgs.stdenv.hostPlatform.system}.delta

        # Extra browsers for software development
        (withLibsecret chromium "chromium")
        # librewolf # nixpkg currently unmaintained
        (withLibsecret vivaldi "vivaldi")
      ];
    };
}
