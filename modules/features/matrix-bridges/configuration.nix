/**
  A private Matrix homeserver (continuwuity) with bridges to WhatsApp and
  Facebook Messenger, so one Matrix client replaces each network's own app.

  Nothing here is reachable from outside the tailnet. continuwuity and the
  bridges listen on localhost only; Tailscale Serve puts the client API at
  https://helios.tail23b06e.ts.net/_matrix with a Tailscale certificate.
  Federation is off, so the server name is just a label in user and room IDs,
  but it can never change without starting over, so it is the tailnet name,
  which also lets clients discover the server from a bare @user:server ID.

  The bridges' sessions (WhatsApp keys, Meta cookies) sit unencrypted in
  /var/lib/mautrix-*. They are deliberately not in the Restic backup:
  re-linking a lost session is cheap, while a backup is one more copy of them.

  One-time setup, by hand, after the first deploy:

  1. `journalctl -u continuwuity` shows a one-time registration token.
     Register @mikl with it in the Matrix client; the first user becomes the
     admin and joins the #admins room.
  2. Register each bridge with the homeserver: in #admins, send
     `!admin appservices register` followed by a code block holding the
     contents of /var/lib/mautrix-whatsapp/whatsapp-registration.yaml, then
     the same for /var/lib/mautrix-meta-messenger/meta-registration.yaml.
     continuwuity keeps them in its database, so this survives restarts.
     The files are only rewritten when deleted (WhatsApp) or keep their
     tokens (Meta), so the registrations stay valid across rebuilds.
  3. Start a chat with @whatsappbot / @messengerbot and send `login`.
*/
{ ... }:
{
  flake.nixosModules.matrixBridges =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      serverName = "helios.tail23b06e.ts.net";
      homeserverPort = 6167;
      homeserverUrl = "http://127.0.0.1:${toString homeserverPort}";
      owner = "@mikl:${serverName}";

      # Shared by both bridges. Only the owner may use them: the WhatsApp
      # module's default lets everyone on the server use relay mode.
      bridgePermissions = {
        "*" = "block";
        ${owner} = "admin";
      };

      # The bridges link libolm by default, which nixpkgs marks insecure.
      # goolm is mautrix's pure-Go replacement. Matrix-side encryption is
      # off below, so neither is exercised; this only drops the dependency.
      withGoolm = pkg: pkg.override { withGoolm = true; };
    in
    {
      services.matrix-continuwuity = {
        enable = true;
        settings.global = {
          server_name = serverName;
          port = [ homeserverPort ];
          allow_federation = false;
          # Only consulted for federation, which is off.
          trusted_servers = [ ];
          # The first account is made with the one-time token continuwuity
          # logs on first start, which works with registration off.
          allow_registration = false;
          # Otherwise it polls continuwuity.org for announcements.
          allow_announcements_check = false;
          well_known.client = "https://${serverName}";
        };
      };

      services.mautrix-whatsapp = {
        enable = true;
        package = withGoolm pkgs.mautrix-whatsapp;
        serviceDependencies = [ "continuwuity.service" ];
        settings = {
          homeserver = {
            address = homeserverUrl;
            domain = serverName;
          };
          # The module listens on [::] by default, which tailscale0 being a
          # trusted interface would open to the whole tailnet.
          appservice = {
            hostname = "127.0.0.1";
            address = "http://127.0.0.1:29318";
          };
          bridge = {
            permissions = bridgePermissions;
            relay.enabled = false;
          };
          provisioning.shared_secret = "disable";
        };
      };

      services.mautrix-meta.package = withGoolm pkgs.mautrix-meta;

      services.mautrix-meta.instances.messenger = {
        enable = true;
        # There's no Synapse to register with; see step 2 above.
        registerToSynapse = false;
        serviceDependencies = [
          config.services.mautrix-meta.instances.messenger.registrationServiceUnit
          "continuwuity.service"
        ];
        settings = {
          network.mode = "messenger";
          homeserver = {
            address = homeserverUrl;
            domain = serverName;
          };
          appservice = {
            id = "messenger";
            bot = {
              username = "messengerbot";
              displayname = "Messenger bridge bot";
            };
          };
          bridge.permissions = bridgePermissions;
          provisioning.shared_secret = "disable";
          # The module requires Matrix-side encryption by default. Bridge,
          # homeserver and their databases all live on this machine and the
          # client reaches it over Tailscale, so it would add moving parts
          # without protecting anything the bridge's own database doesn't
          # already expose.
          encryption = {
            allow = false;
            default = false;
            require = false;
          };
        };
      };

      # Same pattern as the Syncthing UI: Tailscale Serve proxies the Matrix
      # paths to continuwuity, stripping the mount path, so the target repeats
      # it. The serve config persists in tailscaled's state; this reapplies it.
      systemd.services.tailscale-serve-matrix = {
        description = "Serve the Matrix homeserver on the tailnet";
        after = [
          "tailscaled.service"
          "continuwuity.service"
        ];
        wants = [ "tailscaled.service" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          Restart = "on-failure";
          RestartSec = 5;
          ExecStart =
            map
              (
                path:
                "${lib.getExe config.services.tailscale.package} serve --bg --https=443 --set-path=${path} ${homeserverUrl}${path}"
              )
              [
                "/_matrix"
                "/.well-known/matrix"
              ];
        };
      };
    };
}
