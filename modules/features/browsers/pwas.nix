/**
  Desktop launchers for web apps via Home Manager's programs.firefoxpwa
  (PWAsForFirefox). Work apps share a "Reload" profile so sessions stay
  separate from personal browsing; personal apps use the default profile.
*/
{ self, ... }:
{
  flake.homeModules.browsersPwas =
    { pkgs, lib, ... }:
    let
      # Stable ULIDs so profile/site IDs don't churn across rebuilds.
      # Hex is a subset of Crockford base32, but the first character of a ULID
      # only encodes 2 bits (values 0-7). A hash that starts with 8-F gets
      # silently remapped by the ulid crate (8DCF… → 0DCF… on disk).
      mkUlid = seed: "0" + lib.toUpper (builtins.substring 0 25 (builtins.hashString "sha256" seed));

      # Nil ULID is PWAsForFirefox's built-in default profile.
      defaultProfileUlid = "00000000000000000000000000";
      reloadProfileUlid = mkUlid "firefoxpwa:profile:reload";

      siteUlid = id: mkUlid "firefoxpwa:site:${id}";
      appId = id: "FFPWA-${siteUlid id}";

      # Sites without a usable web app manifest (missing, login-gated, or
      # rejected by PWAsForFirefox's parser — see X / Twitter) get an inline
      # data-URL manifest instead. Launching uses the stored config, not a fetch.
      inlineManifest =
        { name, url }:
        "data:application/manifest+json,${
          lib.escapeURL (
            builtins.toJSON {
              inherit name;
              short_name = name;
              start_url = url;
              display = "standalone";
            }
          )
        }";

      apps = {
        harvest = {
          name = "Harvest";
          genericName = "Time Tracking";
          url = "https://reload.harvestapp.com/";
          manifestUrl = "https://reload.harvestapp.com/site.webmanifest";
          iconUrl = "https://id.getharvest.com/favicon.svg";
          iconHash = "sha256-P25jqAr7JRHyl52Omxse1yoXGkThMRk8lCGCbMoUpGA=";
          profile = "reload";
        };
        gmail = {
          name = "Gmail";
          genericName = "Email";
          url = "https://mail.google.com/mail/";
          manifestUrl = "https://mail.google.com/mail/manifest.json";
          iconUrl = "https://www.gstatic.com/images/branding/productlogos/gmail_2026/v2/web/192px.svg";
          iconHash = "sha256-CiQhMUJLeWomJHqO3UHWb6KU2m0XeJdSahm36Brt/bg=";
          profile = "reload";
        };
        google-calendar = {
          name = "Google Calendar";
          genericName = "Calendar";
          url = "https://calendar.google.com/calendar/";
          manifestUrl = "https://calendar.google.com/calendar/manifest.json";
          iconUrl = "https://www.gstatic.com/images/branding/productlogos/calendar_2026/v2/web/192px.svg";
          iconHash = "sha256-f1XNh3siYZSBaNs9LpRowM8/B3ZniUiehToPmTHf+Oo=";
          profile = "reload";
        };
        google-meet = rec {
          name = "Google Meet";
          genericName = "Video Conferencing";
          url = "https://meet.google.com/";
          manifestUrl = inlineManifest { inherit name url; };
          iconUrl = "https://www.gstatic.com/images/branding/productlogos/meet_2026/v2/web/192px.svg";
          iconHash = "sha256-ri6GqgCf1+GVIIK/99T6nsqPRf9G0CmIANU8XWvcs7Q=";
          profile = "reload";
        };
        # Meta is winding down the standalone messenger.com site and steering
        # users to Messenger inside facebook.com instead, so this points
        # straight there rather than relying on a redirect that may go away.
        messenger = rec {
          name = "Messenger";
          genericName = "Messaging";
          url = "https://www.facebook.com/messages/";
          manifestUrl = inlineManifest { inherit name url; };
          iconUrl = "https://upload.wikimedia.org/wikipedia/commons/6/63/Facebook_Messenger_logo_2025.svg";
          iconHash = "sha256-WpfdCU+yolH/kesbbM1//x3V9D/hTcZR/Vl4nPGFT5A=";
          profile = "default";
        };
        # X's official manifest is invalid (screenshots/shortcuts without image
        # URLs); PWAsForFirefox rejects it. Use an inline manifest instead.
        x = rec {
          name = "X";
          genericName = "Social Networking";
          url = "https://x.com/home";
          manifestUrl = inlineManifest { inherit name url; };
          iconUrl = "https://upload.wikimedia.org/wikipedia/commons/c/ce/X_logo_2023.svg";
          iconHash = "sha256-nlK29rcb4uO9o0xo1J4Krww1Q22tGqNnu6dL+3wp6s4=";
          profile = "default";
        };
        claude = {
          name = "Claude";
          genericName = "AI Assistant";
          url = "https://claude.ai/";
          manifestUrl = "https://claude.ai/manifest.json";
          iconUrl = "https://claude.ai/favicon.svg";
          iconHash = "sha256-sVCIi8clevg+O4XTwr5ClPiJhgJvgWj2wS/B/eZpc1A=";
          profile = "reload";
        };
        # The page links digested asset URLs that change on every deploy;
        # Phoenix also serves the undigested originals, which stay put.
        marskal-preview = {
          name = "Marskal Preview";
          genericName = "Task Management";
          url = "https://preview.marskal.app/";
          manifestUrl = "https://preview.marskal.app/manifest.webmanifest";
          iconUrl = "https://preview.marskal.app/images/icon.svg";
          iconHash = "sha256-ysdZg3/JamIGCGa8MninHlzlKqmU93ICdXCQ80NdIZI=";
          profile = "default";
        };
        # No Linux build of the Tauri desktop app. The site is a real PWA
        # (manifest.webmanifest, standalone display). A logged-out session
        # redirects to readwise.io/to_reader, which allowedDomains keeps here.
        readwise-reader = {
          name = "Readwise Reader";
          genericName = "Reading";
          url = "https://read.readwise.io/";
          manifestUrl = "https://read.readwise.io/manifest.webmanifest";
          iconUrl = "https://read.readwise.io/logo-dark.svg";
          iconHash = "sha256-7nhZLxtrAAS7CcJ3VtmwbSlfTbm7/w/fmxOIqwIXWtI=";
          profile = "default";
        };
      };

      mkIcon =
        app:
        pkgs.fetchurl {
          url = app.iconUrl;
          hash = app.iconHash;
        };

      mkIconPng =
        svg:
        pkgs.runCommand "pwa-icon.png" { nativeBuildInputs = [ pkgs.librsvg ]; } ''
          rsvg-convert -w 128 -h 128 ${svg} -o $out
        '';

      toFirefoxSite = app: {
        inherit (app) name url manifestUrl;
        desktopEntry = {
          categories = [ "Network" ];
          icon = mkIcon app;
        };
        settings.config.icon_url = app.iconUrl;
        # Home Manager stores only name and start_url as the site's manifest,
        # but the runtime reads manifest.scope from config.json to decide
        # what's in scope. Without it that check throws, and out-of-scope
        # links load inside the PWA instead of the default browser. The
        # spec's default scope -- the start URL's directory -- matches every
        # app here, including the manifests that declare one (Gmail's /mail/,
        # Calendar's /calendar/).
        settings.manifest.scope = lib.head (builtins.match "(.*/)[^/]*" app.url);
      };

      sitesFor =
        profile:
        lib.mapAttrs' (id: app: lib.nameValuePair (siteUlid id) (toFirefoxSite app)) (
          lib.filterAttrs (_: app: app.profile == profile) apps
        );

      # Plasma's task manager matches StartupWMClass against resourceName
      # *before* the Wayland app_id, and KWin takes a Wayland window's
      # resourceName from the basename of the client's /proc/<pid>/exe --
      # neither argv[0] (`exec -a`) nor --name/--class touch it. So every PWA
      # would be grouped under Firefox unless the runtime it execs is itself
      # a file named FFPWA-<ulid>: give each app its own copy of the runtime
      # binary next to the shared libraries it resolves relative to itself.
      # firefoxpwa always execs "runtime/firefox", so that stays behind as a
      # shim picking the right copy out of MOZ_APP_LAUNCHER.
      pwaSysdata =
        let
          runtimeShim = pkgs.writeShellScript "firefoxpwa-runtime" ''
            set -euo pipefail
            self=$(dirname "$0")
            app=''${MOZ_APP_LAUNCHER:-}
            # Fall back to the stock runtime when nothing asked for a named
            # copy -- execing "firefox" here would just re-enter this shim.
            if [[ -n $app && -x $self/$app ]]; then
              exec "$self/$app" "$@"
            fi
            exec "$self/.firefox-real" "$@"
          '';
        in
        pkgs.runCommand "firefoxpwa-sysdata" { } ''
          mkdir -p $out
          cp -a ${pkgs.firefoxpwa}/share/firefoxpwa/. $out/
          chmod -R u+w $out/runtime
          realRuntime=$(readlink -f $out/runtime/firefox)
          rm -f $out/runtime/firefox
          for name in ${lib.escapeShellArgs (lib.mapAttrsToList (id: _: appId id) apps)}; do
            install -m755 "$realRuntime" "$out/runtime/$name"
          done
          ln -s "$realRuntime" $out/runtime/.firefox-real
          cp ${runtimeShim} $out/runtime/firefox
        '';

      # Runtime prefs, written as user.js into every PWA profile. They can't
      # go in the Firefox enterprise policy: its Preferences policy only
      # accepts a fixed set of prefixes and rejects firefoxpwa.*
      # ("not allowed for stability reasons", visible in about:policies).
      # user.js is reapplied on every start, which also matters because the
      # runtime resets these prefs' *default* values on every launch.
      #
      # openOutOfScopeInDefaultBrowser hands links outside a PWA's manifest
      # scope to the default browser (xdg-open) instead of loading them in
      # the PWA. The scope check is prefix + path, so e.g. facebook.com/foo
      # escapes Messenger's /messages/. allowedDomains is host-only and
      # global to every PWA: it keeps login redirects inside the app that
      # started them. readwise.io is where Reader sends a logged-out session.
      #
      # linksTarget 1 (the runtime's default) forces target="_blank" links
      # into the current tab. Don't use 2 (new window): the window opens
      # before the out-of-scope check cancels the load and hands the URL to
      # the default browser, so every external link leaves an empty PWA
      # window behind. It's set explicitly to overwrite a 2 that an earlier
      # user.js left in prefs.js.
      pwaPrefs = {
        "firefoxpwa.openOutOfScopeInDefaultBrowser" = true;
        "firefoxpwa.allowedDomains" = "accounts.google.com,id.getharvest.com,readwise.io";
        "firefoxpwa.linksTarget" = 1;
      };
      pwaUserJs = lib.concatLines (
        lib.mapAttrsToList (
          name: value: "user_pref(${builtins.toJSON name}, ${builtins.toJSON value});"
        ) pwaPrefs
      );

      mkLauncher =
        id: app:
        let
          ulid = siteUlid id;
        in
        pkgs.writeShellScript "launch-${appId id}" ''
          set -euo pipefail
          # Pull LD_LIBRARY_PATH / MOZ_SYSTEM_DIR / etc. from the firefoxpwa
          # wrapper without taking its hardcoded MOZ_APP_LAUNCHER.
          eval "$(${pkgs.gnused}/bin/sed '/^exec /,$d; /^#!/d' ${lib.getExe pkgs.firefoxpwa})"
          export MOZ_APP_LAUNCHER=${lib.escapeShellArg (appId id)}
          export FFPWA_SYSDATA=${lib.escapeShellArg pwaSysdata}
          extra=()
          if [[ $# -gt 0 && -n "''${1:-}" ]]; then
            extra+=(--protocol "$1")
          elif [[ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null; then
            # A plain launch of an app that is already open goes to its
            # window rather than opening a second one. Launches with a URL
            # still go through, so the link gets opened.
            addr=$(hyprctl clients -j \
              | ${lib.getExe pkgs.jq} -r --arg c ${lib.escapeShellArg (appId id)} \
                  'map(select(.class == $c)) | sort_by(.focusHistoryID) | first | .address // empty')
            if [[ -n $addr ]]; then
              exec hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null
            fi
          fi
          # Both firefoxpwa wrappers *prefix* FFPWA_SYSDATA with the package's
          # own share dir (makeWrapper `--prefix FFPWA_SYSDATA :`), but the
          # binary reads the variable as a single path -- going through them
          # would turn our override into "<pkg-sysdata>:<our-sysdata>", which
          # is not a directory ("Runtime not installed"). Exec the unwrapped
          # binary so the override survives.
          exec ${lib.escapeShellArg "${pkgs.firefoxpwa}/bin/.firefoxpwa-wrapped"} site launch ${ulid} "''${extra[@]}"
        '';
    in
    {
      programs.firefoxpwa = {
        enable = true;
        settings.config = {
          runtime_enable_wayland = true;
          runtime_use_portals = true;
        };
        profiles = {
          ${defaultProfileUlid} = {
            name = "Default";
            sites = sitesFor "default";
          };
          ${reloadProfileUlid} = {
            name = "Reload";
            sites = sitesFor "reload";
          };
        };
      };

      xdg.dataFile = lib.mkMerge (
        [
          (lib.genAttrs' [ defaultProfileUlid reloadProfileUlid ] (
            ulid: lib.nameValuePair "firefoxpwa/profiles/${ulid}/user.js" { text = pwaUserJs; }
          ))
        ]
        ++ lib.mapAttrsToList (
          id: app:
          let
            svg = mkIcon app;
            name = appId id;
          in
          {
            "icons/hicolor/scalable/apps/${name}.svg".source = svg;
            "icons/hicolor/128x128/apps/${name}.png".source = mkIconPng svg;
          }
        ) apps
      );

      # Override the Home Manager-generated launchers: theme icon, process
      # name / app_id, and StartupWMClass all equal FFPWA-<ulid> so KDE keeps
      # each PWA on its own task-manager entry.
      xdg.desktopEntries = lib.mkMerge (
        lib.mapAttrsToList (id: app: {
          ${appId id} = {
            genericName = app.genericName;
            icon = lib.mkForce (appId id);
            exec = lib.mkForce "${mkLauncher id app} %u";
            settings.StartupWMClass = appId id;
          };
        }) apps
      );
    };

  flake.nixosModules.browsersPwas =
    { pkgs, ... }:
    {
      # Each PWA is its own Firefox profile, so the password manager has to
      # come along for any of them to be usable.
      imports = [ self.nixosModules.linuxDesktopOnePassword ];

      # Lets the PWAsForFirefox extension talk to the native host.
      programs.firefox.nativeMessagingHosts.packages = [ pkgs.firefoxpwa ];
    };
}
