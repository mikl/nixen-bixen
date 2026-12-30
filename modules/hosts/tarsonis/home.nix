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
        self.homeModules.eldritchHerdr
        self.homeModules.hyprlandHomeManager
        self.homeModules.linuxDesktopBasis
        self.homeModules.linuxDesktopDevelop
        self.homeModules.linuxDesktopEmailClient
        self.homeModules.linuxDesktopKDE
        self.homeModules.linuxDesktopSyncthing
        self.homeModules.localdevHomeManager
        self.homeModules.neoVimNVF
        self.homeModules.niriHomeManager
        self.homeModules.sonora
        self.homeModules.umbrielHomeManager
        self.homeModules.studioDisplayBrightness
      ];

      /**
        Apple Studio Display plus the Framework's internal panel.

        The Studio Display appears as two connectors because it is a tiled 5K
        panel: its EDID carries a DisplayID Tiled Display Topology block
        declaring 2 horizontal tiles of 2560x2880. That is the pre-DSC way of
        pushing 5120x2880 over DisplayPort, and the kernel exposes one
        connector per tile. This link does negotiate DSC, so tile 0 alone
        carries the whole image and tile 1 carries nothing.

        Both tiles present byte-identical EDID, and niri refuses to let two
        outputs share an identity: on finding a duplicate it strips make,
        model and serial from the later connector (`tty.rs`, "duplicates
        make/model/serial of existing connector, unnaming"). The surviving
        tile keeps the Apple identity, so the rule below matches it by EDID
        and holds whichever USB-C port the cable is in. The stripped tile is
        left to niri-arrange-displays, which switches off outputs it cannot
        identify — nothing in the config can name one, since matching by
        make/model/serial is exactly what the stripping removes.

        The two external displays are never attached at once, so both sit at
        the origin, which keeps the panel to the left of whichever is present.

        Every output is named by EDID rather than connector. For the panel
        that buys nothing over eDP-1, which never moves — but it does mean a
        Framework mainboard swap keeps the rule, while a screen replacement
        would need the new model number here.

        Positions are logical (post-scale) pixels: the Studio Display is
        2560x1440 at 2x, the internal panel 1694x1129 at 1.7, hence the -1695
        that parks it just off the primary's left edge.
      */
      local.niri.outputs = ''
        output "Apple Computer Inc StudioDisplay 0x2D5687B6" {
            mode "5120x2880@60"
            scale 2
            position x=0 y=0
            focus-at-startup
        }

        // The ASUS ProArt 6K that stands in for the Studio Display at the
        // other desk. Unlike the Studio Display this one needs no tile
        // trickery: at 6K it negotiates DSC and arrives as a single connector,
        // so there is no ghost to switch off.
        //
        // The refresh rate is 59.992, not 60, and niri compares refresh rates
        // for exact equality in millihertz — "@60" would quietly miss and fall
        // back to the preferred mode instead.
        output "ASUSTek COMPUTER INC PA32QCV TALMSB011930" {
            mode "6016x3384@59.992"
            scale 2
            position x=0 y=0
            focus-at-startup
        }

        // The panel reports no serial, and niri substitutes "Unknown" for the
        // missing field rather than dropping it.
        output "BOE NE135A1M-NY1 Unknown" {
            mode "2880x1920@120"
            scale 1.7
            position x=-1695 y=0
        }
      '';

      /**
        The rules that pin a screen rather than a desktop, so they stay here
        where the output names mean something.

        Brave Origin is the one kwinrulesrc rule of that kind. KWin recorded
        `screen=2` for it, from a larger monitor setup than this one — the
        built-in panel is what "second screen" means today. Two further
        screen-pinned rules are left out for want of anything to map them
        onto: Chromium's `screen=1`, and the Google Meet PWA's `screen=3`.

        Jellyfin goes to that same second screen, leaving the Studio Display
        free. Its fullscreen rule lives in the niri feature, this being the
        half that names an output. Undocked there is no second screen to send
        it to, and niri then opens it on the focused output as usual — which
        is the wanted behaviour, and why no fallback is spelled out here.
        Landing on an unfocused output does not pull focus along with it, so
        this does not interrupt whatever is on the main screen.
      */
      local.niri.extraConfig = ''
        window-rule {
            match app-id=r#"(?i)^brave-origin$"#
            open-on-output "BOE NE135A1M-NY1 Unknown"
            open-maximized true
        }

        window-rule {
            match app-id=r#"(?i)^org\.jellyfin\.JellyfinDesktop$"#
            open-on-output "BOE NE135A1M-NY1 Unknown"
        }
      '';

      /**
        The same screens for the Hyprland session. Unlike niri, Hyprland can
        be told each panel's colour primaries (`cm`), so sRGB content is
        mapped into the wide gamut instead of being stretched across it.
        Both externals are P3 panels with a D65 white point, which is Display
        P3 (`dp3`). The ProArt's EDID primaries are DCI-P3's, but its white
        point is D65 rather than DCI's greenish one, so `dcip3` would tint
        everything.

        Externals are matched by description (`hyprctl monitors` shows it), so
        they keep their rule in either USB-C port. The ghost tile of the
        Studio Display is switched off by the Hyprland feature.

        The panel runs at 5/3 rather than niri's 1.7: Hyprland wants a scale
        that divides the mode into whole logical pixels, and 1.7 does not
        (2880 / 1.7 = 1694.1). 5/3 gives 1728x1152, hence -1728.

        The panel's own primaries are a little wider than sRGB (greens most
        of all), so it takes them from its EDID rather than the sRGB default.
        It runs VRR all the time (30–120 Hz), letting an idle desktop drop its
        refresh rate to save power. Its link only takes 8 bpc, so no bitdepth.
      */
      local.hyprland.monitors = ''
        hl.monitor({
            output = "desc:Apple Computer Inc StudioDisplay 0x2D5687B6",
            mode = "5120x2880@60", scale = 2, position = "0x0",
            bitdepth = 10, cm = "dp3",
        })
        hl.monitor({
            output = "desc:ASUSTek COMPUTER INC PA32QCV TALMSB011930",
            mode = "6016x3384@60", scale = 2, position = "0x0",
            bitdepth = 10, cm = "dp3",
        })
        hl.monitor({
            output = "eDP-1",
            mode = "2880x1920@120", scale = 1.666667, position = "-1728x0",
            vrr = 1, cm = "edid",
        })
      '';

      local.hyprland.extraConfig = ''
        -- niri's touchpad accel-speed 0.2, on the Framework touchpad only.
        hl.device({ name = "pixa3854:00-093a:0274-touchpad", sensitivity = 0.2 })

        -- Brave Origin and Jellyfin on the laptop panel; see local.niri.extraConfig.
        hl.window_rule({ name = "brave-origin", match = { class = "(?i)brave-origin" }, monitor = "eDP-1", scrolling_width = 1.0 })
        hl.window_rule({ name = "jellyfin-panel", match = { class = "(?i)org\\.jellyfin\\.JellyfinDesktop" }, monitor = "eDP-1" })
      '';

      /**
        The same screens for the Umbriel session. The externals are named by
        the identity `umbriel outputs` prints ("make model serial"), here
        assumed to read the same as niri's; the panel by connector, since
        its missing serial makes its identity a guess.

        `color_profile = "edid"` takes each panel's primaries from its EDID,
        and `sdr_gamut = "srgb"` maps untagged sRGB content into them: the
        Umbriel counterpart of Hyprland's `cm`. Under it Umbriel composites
        in FP16 and gives up direct scanout, at some GPU cost. The ProArt's
        EDID carries DCI-P3 primaries with a D65 white point, so EDID gets it
        right where Hyprland's `dcip3` preset would tint it.

        The panel runs at 5/3, as under Hyprland, for whole logical pixels.
      */
      local.umbriel.settings = {
        output = {
          "Apple Computer Inc StudioDisplay 0x2D5687B6" = {
            mode = "5120x2880@60";
            scale = 2.0;
            position = [
              0
              0
            ];
            focus_at_startup = true;
            bit_depth = 10;
            color_profile = "edid";
            sdr_gamut = "srgb";
          };
          "ASUSTek COMPUTER INC PA32QCV TALMSB011930" = {
            mode = "6016x3384@59.992";
            scale = 2.0;
            position = [
              0
              0
            ];
            focus_at_startup = true;
            bit_depth = 10;
            color_profile = "edid";
            sdr_gamut = "srgb";
          };
          eDP-1 = {
            mode = "2880x1920@120";
            scale = 1.666667;
            position = [
              (-1728)
              0
            ];
            vrr = "always";
            color_profile = "edid";
            sdr_gamut = "srgb";
          };
        };

        # niri's touchpad accel-speed 0.2, on the Framework touchpad only.
        input.device = [
          {
            name = "PIXA3854:00 093A:0274 Touchpad";
            sensitivity = 0.2;
          }
        ];

        # Brave Origin and Jellyfin on the laptop panel; see local.niri.extraConfig.
        window_rule = lib.mkAfter [
          {
            match.app_id = "^brave-origin$";
            default_output = "eDP-1";
            default_scrolling_extent = 1.0;
          }
          {
            match.app_id = "^org\\.jellyfin\\.JellyfinDesktop$";
            default_output = "eDP-1";
          }
        ];
      };

      # KWallet no longer owns the secret service. The PAM half of that lives
      # in the luksAutoLogin module; this keeps KDE apps from opening the
      # wallet themselves. The old wallet file stays where it is.
      programs.plasma.configFile.kwalletrc.Wallet.Enabled = false;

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

      # Herdr's desktop client. The core (`hc`) comes from devAiHomeManager.
      home.packages = [ pkgs.herdr-desktop ];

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
