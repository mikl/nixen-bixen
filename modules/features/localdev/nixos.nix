/**
  Local development config for NixOS
*/
{ ... }:
{
  flake.nixosModules.localdev =
    { config, lib, ... }:
    {
      # Published container ports bypass the NixOS firewall, so bind them to
      # localhost unless a port mapping names another address explicitly.
      virtualisation.docker.daemon.settings = lib.mkIf config.virtualisation.docker.enable {
        ip = "127.0.0.1";
      };

      # Allow non-root users to pass settings to the Nix daemon (needed by devenv).
      nix.settings.trusted-users = [
        "root"
        "mikl"
      ];
      # Prebuilt devenv, from the upstream flake (see flake.nix).
      nix.settings.extra-substituters = [ "https://devenv.cachix.org" ];
      nix.settings.extra-trusted-public-keys = [
        "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
      ];
      # Let Docker containers reach dev servers running on the host. Matched
      # on Docker's bridges (docker0 and Compose's br-*) rather than its
      # address range, which a LAN in 172.16.0.0/12 would also match.
      networking.firewall.extraInputRules = ''
        iifname "docker0" tcp dport 3000 accept comment "docker -> host dev servers"
        iifname "br-*" tcp dport 3000 accept comment "docker compose -> host dev servers"
      '';
    };
}
