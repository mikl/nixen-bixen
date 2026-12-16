/**
  ldddns: publishes running Docker containers as <name>.local over Avahi.
*/
{ ... }:
{
  flake.nixosModules.ldddns =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.ldddns;
    in
    {
      options.services.ldddns = {
        enable = lib.mkEnableOption "ldddns, Local Docker Development DNS";

        package = lib.mkOption {
          type = lib.types.package;
          default = pkgs.callPackage ./_package.nix { };
          defaultText = lib.literalMD "ldddns, built from this flake";
          description = "The ldddns package to use.";
        };

        hostnameLookup = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "env:VIRTUAL_HOST"
            "containerName"
          ];
          description = "Methods for looking up hostnames for containers, in order.";
        };

        ignoreDockerComposeOneoff = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether to ignore docker-compose one-off containers.";
        };
      };

      config = lib.mkIf cfg.enable {
        virtualisation.docker.enable = lib.mkDefault true;

        services.avahi = {
          enable = true;
          nssmdns4 = true; # Plugs Avahi into NSS for .local lookups.
          # ldddns publishes its records as user services.
          settings.publish = {
            disable-publishing = false;
            disable-user-service-publishing = false;
            publish-addresses = true;
          };
        };

        systemd.services.ldddns = {
          description = "Local Docker Development DNS";
          documentation = [ "https://ldddns.arnested.dk" ];
          bindsTo = [
            "docker.service"
            "avahi-daemon.service"
          ];
          after = [
            "docker.service"
            "avahi-daemon.service"
          ];
          wantedBy = [ "docker.service" ];

          environment = {
            LDDDNS_HOSTNAME_LOOKUP = lib.concatStringsSep "," cfg.hostnameLookup;
            LDDDNS_IGNORE_DOCKER_COMPOSE_ONEOFF = lib.boolToString cfg.ignoreDockerComposeOneoff;
          };

          # Talks only to the Docker and D-Bus sockets, so lock it down hard.
          serviceConfig = {
            Type = "notify";
            ExecStart = "${lib.getExe cfg.package} start";
            Restart = "on-failure";
            SupplementaryGroups = [ "docker" ];
            CapabilityBoundingSet = "";
            DevicePolicy = "closed";
            IPAddressDeny = "any";
            LockPersonality = true;
            MemoryDenyWriteExecute = true;
            NoNewPrivileges = true;
            PrivateDevices = true;
            PrivateNetwork = true;
            PrivateUsers = true;
            ProtectClock = true;
            ProtectControlGroups = true;
            ProtectHome = true;
            ProtectHostname = true;
            ProtectKernelLogs = true;
            ProtectKernelModules = true;
            ProtectKernelTunables = true;
            RestrictAddressFamilies = [ "AF_UNIX" ];
            RestrictNamespaces = true;
            RestrictRealtime = true;
            SystemCallArchitectures = "native";
            SystemCallErrorNumber = "EPERM";
            SystemCallFilter = [ "@system-service" ];
            UMask = "0777";
          };
        };
      };
    };
}
