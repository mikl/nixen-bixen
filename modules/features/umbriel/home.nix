/**
  Umbriel config that mirrors the niri and Hyprland setups: a scrolling
  layout of columns, workspaces stacked vertically, Noctalia as the shell,
  and the same window placement and key bindings wherever Umbriel has an
  equivalent. Its action names are listed by `umbriel msg --help`, its
  settings by `umbriel config schema`.

  The config is TOML, built from local.umbriel.settings so that a host can
  add its outputs and output-specific rules to it. Window rules combine in
  order, later ones winning, so a host's rules go after these (mkAfter).
  The generated file is checked with `umbriel config validate` at build
  time, so a misspelt key fails the switch rather than the login.

  What does not carry over from niri:
  - Window rules match case-sensitively (ECMAScript regexes with no inline
    flags), so the (?i) of the niri rules is gone and each pattern names
    the app ID as the app sets it.
  - niri's split between "screen-capture" and "screencast": block_capture
    blanks a window in screenshots too, so mail and chat stay capturable
    here, and only the credential stores are blocked.
  - Mod+Ctrl+Period (expel from column), Mod+Ctrl+Alt+F (expand column),
    Mod+Ctrl+C (centre visible columns) and Mod+Ctrl+Shift+R (reset
    height): no matching action.
  - Ghostty's and the browsers' own maximize request is not suppressed;
    layout.client_maximize = "column" makes it a full-width column, which
    Mod+Ctrl+R steps back down from.
  - Nothing switches off the Studio Display's dead second tile, as
    niri-arrange-displays does: Umbriel does not list it as an output.
*/
{ ... }:
{
  flake.homeModules.umbrielHomeManager =
    {
      pkgs,
      lib,
      config,
      osConfig ? null,
      ...
    }:
    let
      toml = pkgs.formats.toml { };
      umbriel = if osConfig != null then osConfig.programs.umbriel.package else pkgs.umbriel;
      noctaliaBin = lib.getExe pkgs.noctalia;

      # Umbriel counterpart of niri-arrange-displays. A named workspace can
      # have only one home output, and no two outputs may list the same
      # name, but the main screen is whichever external is attached: the
      # Studio Display at one desk, the ProArt at the other, never both.
      # Left to themselves the named workspaces land on whatever output
      # came up first, which is usually the laptop panel. So this watches
      # the outputs and, whenever the set of enabled ones changes, moves them
      # to the first external and puts them first there, in order. Only on a
      # change, so that moving workspaces by hand sticks.
      arrangeDisplays = pkgs.writeShellApplication {
        name = "umbriel-arrange-displays";
        runtimeInputs = [
          umbriel
          pkgs.jq
        ];
        text = ''
          names=(${lib.escapeShellArgs workspaceNames})

          place() {
              local main workspaces focused i name index output tries

              main=$(umbriel outputs --json | jq -r '
                  [.[] | select(.enabled and (.name | test("^(eDP-|LVDS|DSI-)") | not))]
                  | .[0].name // empty
              ')
              # Laptop on its own: nowhere else for them to go.
              [[ -n "$main" ]] || return 0

              workspaces=$(umbriel workspaces --json)
              focused=$(printf '%s' "$workspaces" | jq -r '.[] | select(.focused) | .id')

              for name in "''${names[@]}"; do
                  output=$(printf '%s' "$workspaces" \
                      | jq -r --arg n "$name" '.[] | select(.name == $n) | .output')
                  [[ -n "$output" && "$output" != "$main" ]] || continue
                  umbriel msg workspace-move-to-output "$main" "$name"
              done

              # A moved workspace goes in after the ones already there, so
              # bubble each named one up to its place. workspace-move-up
              # acts on the focused workspace and swaps it with the one above.
              i=1
              for name in "''${names[@]}"; do
                  tries=0
                  while [[ $tries -lt 64 ]]; do
                      tries=$((tries + 1))
                      index=$(umbriel workspaces --json \
                          | jq -r --arg n "$name" --arg o "$main" \
                              '.[] | select(.name == $n and .output == $o) | .index')
                      [[ -n "$index" && "$index" -gt "$i" ]] || break
                      umbriel msg workspace-switch "$name"
                      umbriel msg workspace-move-up
                  done
                  i=$((i + 1))
              done

              # Moving and switching took focus along; hand it back.
              [[ -n "$focused" ]] || return 0
              read -r index output < <(umbriel workspaces --json \
                  | jq -r --arg id "$focused" '.[] | select(.id == $id) | "\(.index) \(.output)"')
              [[ -n "$index" ]] || return 0
              umbriel msg workspace-switch --index "$index" --output "$output"
          }

          # The event fires on every commit, so act only when the set of
          # enabled outputs changes. The first event is the current state.
          last=
          umbriel subscribe outputs \
              | jq --unbuffered -r '[.data[] | select(.enabled) | .name] | sort | join(" ")' \
              | while read -r enabled; do
                  [[ "$enabled" != "$last" ]] || continue
                  last=$enabled
                  place || echo "umbriel-arrange-displays: placing workspaces failed" >&2
              done
        '';
      };

      # A spawn action running `noctalia msg <args>`. Umbriel runs the rest of
      # the string through the shell.
      msg = args: "spawn ${noctaliaBin} msg ${lib.concatStringsSep " " args}";

      # Same workspaces as niri, in the same order.
      workspaceNames = [
        "udforskning"
        "kodning"
        "officin"
        "snak"
      ];

      # The keymap comes from services.xserver.xkb, like niri reads it from
      # locale1.
      xkb =
        if osConfig != null then
          osConfig.services.xserver.xkb
        else
          {
            layout = "us";
            variant = "";
            model = "";
            options = "";
          };

      # One rule per list of app IDs, anchored at both ends: Umbriel's
      # patterns match any part of the value.
      appIds = ids: map (id: "^${id}$") ids;

      browsers = [
        "zen.*"
        "vivaldi.*"
        "chromium(-browser)?"
      ];

      # Default flags for a bind that should not auto-repeat.
      once = action: {
        inherit action;
        repeat = false;
      };
      locked = action: {
        inherit action;
        allow_when_locked = true;
      };

      # Mod+1..9 and Mod+Ctrl+1..9. The named workspaces sit first, so
      # 1–4 reach them by name and the rest by position, as under niri.
      workspaceBinds = lib.listToAttrs (
        lib.concatMap (
          i:
          let
            target =
              if i <= lib.length workspaceNames then
                lib.elemAt workspaceNames (i - 1)
              else
                "--index ${toString i}";
          in
          [
            (lib.nameValuePair "Mod+${toString i}" "workspace-switch ${target}")
            (lib.nameValuePair "Mod+Ctrl+${toString i}" "column-move-to-workspace ${target}")
          ]
        ) (lib.range 1 9)
      );

      configFile =
        pkgs.runCommand "umbriel-config.toml"
          {
            nativeBuildInputs = [ umbriel ];
            src = toml.generate "umbriel-config.toml" config.local.umbriel.settings;
          }
          ''
            export HOME=$TMPDIR XDG_CONFIG_HOME=$TMPDIR XDG_RUNTIME_DIR=$TMPDIR
            umbriel config validate -c "$src"
            cp "$src" "$out"
          '';
    in
    {
      options.local.umbriel.settings = lib.mkOption {
        inherit (toml) type;
        default = { };
        description = ''
          ~/.config/umbriel/config.toml as an attribute set. Hosts add their
          outputs (keyed by connector or by the identity `umbriel outputs`
          prints) and output-specific window rules. The Umbriel counterpart
          of local.niri.outputs and local.niri.extraConfig.
        '';
      };

      config = {
        home.packages = [ umbriel ]; # `umbriel msg` and friends outside the session

        xdg.configFile."umbriel/config.toml".source = configFile;

        local.umbriel.settings = {
          general = {
            # The session target already pulls in XDG autostart.
            autostart = [ noctaliaBin
              (lib.getExe arrangeDisplays)
            ];
            # As under Hyprland: a single-instance app that is launched again
            # (1Password, say) gets focus rather than only an urgency mark.
            focus_on_activate = true;
          };

          environment = {
            XCURSOR_THEME = "breeze_cursors";
            XCURSOR_SIZE = "48";
          };

          input = {
            keyboard = {
              inherit (xkb)
                layout
                variant
                model
                options
                ;
              numlock_toggle = true;
            };
            focus.follows_mouse = "sloppy";
            cursor = {
              theme = "breeze_cursors";
              size = 48;
            };
            touchpad = {
              tap = true;
              natural_scroll = true;
              tap_button_map = "left_right_middle";
              click_method = "clickfinger";
              disable_while_typing = true;
            };
          };

          layout = {
            mode = "scrolling";
            # niri's `gaps 12`.
            gap = 12;
            extent_presets = [
              0.33333
              0.5
              0.66667
            ];
            client_maximize = "column";
            scrolling = {
              default_extent_fraction = 0.5;
              # niri's center-focused-column "never".
              center_focused = "never";
            };
          };

          appearance = {
            # Matches Noctalia's background_radius.
            corner_radius = 12;
            border_width = 2;
            # Blur behind Noctalia's surfaces only (the layer rules below),
            # as under Hyprland: re-blurring windows across the 6K panel
            # every frame is more than the integrated GPU can afford.
            blur.radius = 3;
          };

          colors.border = {
            focused = "#3daee9ff";
            unfocused = "#4d4d4dff";
          };

          # Named workspaces are global in Umbriel: one of each per session,
          # on whichever output holds it.
          workspace = lib.imap1 (i: name: {
            inherit name;
            order = i;
            persistent = true;
          }) workspaceNames;

          # Scratchpads: apps that belong to no workspace, reached by their
          # own key or the launcher. Their windows go there by the rules
          # below; the key launches the app when the scratchpad is empty.
          scratchpad = [
            {
              name = "1password";
              spawn_when_empty = "1password";
            }
            {
              name = "sonora";
              spawn_when_empty = "sonora";
            }
          ];

          keybinds = workspaceBinds // {
            # Programs and Noctalia panels.
            "Mod+Ctrl+T" = once "spawn ghostty";
            "Mod+Ctrl+E" = once "spawn luciole";
            "Mod+Ctrl+D" = once (msg [
              "panel-toggle"
              "launcher"
            ]);
            "Mod+Space" = once (msg [
              "panel-toggle"
              "launcher"
            ]);
            "Mod+Alt+V" = once (msg [
              "panel-toggle"
              "clipboard"
            ]);
            "Mod+Ctrl+A" = once (msg [
              "panel-toggle"
              "control-center"
              "home"
            ]);
            "Mod+Ctrl+N" = once (msg [
              "panel-toggle"
              "control-center"
              "notifications"
            ]);
            "Mod+Ctrl+Shift+W" = once (msg [
              "panel-toggle"
              "wallpaper"
            ]);
            "Mod+Tab" = once (msg [ "window-switcher" ]);
            "Mod+P" = once "scratchpad-toggle 1password";
            "Mod+M" = once "scratchpad-toggle sonora";
            "Mod+Shift+Comma" = once (msg [ "settings-toggle" ]);
            "Mod+Ctrl+B" = once (msg [ "bar-toggle" ]);
            "Mod+Shift+A" = once (msg [ "caffeine-toggle" ]);
            "Mod+Shift+Slash" = once "cheatsheet-toggle";

            # Session.
            "Mod+Ctrl+Q" = once (msg [
              "session"
              "lock"
            ]);
            "Mod+Alt+L" = once (msg [
              "session"
              "lock"
            ]);
            "Ctrl+Alt+Delete" = once "session-quit";
            "Mod+Shift+E" = once "session-quit";
            "Mod+Escape" = {
              action = "shortcuts-inhibit-toggle";
              allow_when_inhibited = true;
              repeat = false;
            };

            # Volume, brightness, media.
            "XF86AudioRaiseVolume" = locked (msg [ "volume-up" ]);
            "XF86AudioLowerVolume" = locked (msg [ "volume-down" ]);
            "XF86AudioMute" = locked (msg [ "volume-mute" ]);
            "XF86AudioMicMute" = locked (msg [ "mic-mute" ]);
            "XF86MonBrightnessUp" = locked (msg [ "brightness-up" ]);
            "XF86MonBrightnessDown" = locked (msg [ "brightness-down" ]);
            "XF86AudioPlay" = locked "spawn playerctl play-pause";
            "XF86AudioPrev" = locked "spawn playerctl previous";
            "XF86AudioNext" = locked "spawn playerctl next";

            "Mod+Ctrl+O" = once "overview-toggle";
            "Mod+Q" = once "window-close";

            # Focus and move: left/right between columns, up/down within one.
            "Mod+Left" = "window-focus-left";
            "Mod+Down" = "window-focus-down";
            "Mod+Up" = "window-focus-up";
            "Mod+Right" = "window-focus-right";
            "Mod+H" = "window-focus-left";
            "Mod+J" = "window-focus-down";
            "Mod+K" = "window-focus-up";
            "Mod+L" = "window-focus-right";

            "Mod+Ctrl+Left" = "column-move-left";
            "Mod+Ctrl+Down" = "window-move-down";
            "Mod+Ctrl+Up" = "window-move-up";
            "Mod+Ctrl+Right" = "column-move-right";
            "Mod+Ctrl+H" = "column-move-left";
            "Mod+Ctrl+J" = "window-move-down";
            "Mod+Ctrl+K" = "window-move-up";
            "Mod+Ctrl+L" = "column-move-right";

            "Mod+Home" = "column-focus-first";
            "Mod+End" = "column-focus-last";
            "Mod+Ctrl+Home" = "column-move-to-first";
            "Mod+Ctrl+End" = "column-move-to-last";

            "Mod+Shift+Left" = "output-focus-left";
            "Mod+Shift+Down" = "output-focus-down";
            "Mod+Shift+Up" = "output-focus-up";
            "Mod+Shift+Right" = "output-focus-right";
            "Mod+Shift+H" = "output-focus-left";
            "Mod+Shift+J" = "output-focus-down";
            "Mod+Shift+K" = "output-focus-up";
            "Mod+Shift+L" = "output-focus-right";

            "Mod+Shift+Ctrl+Left" = "column-move-to-output-left";
            "Mod+Shift+Ctrl+Down" = "column-move-to-output-down";
            "Mod+Shift+Ctrl+Up" = "column-move-to-output-up";
            "Mod+Shift+Ctrl+Right" = "column-move-to-output-right";

            # Workspaces, stacked vertically.
            "Mod+Page_Down" = "workspace-next";
            "Mod+Page_Up" = "workspace-previous";
            "Mod+U" = "workspace-next";
            "Mod+I" = "workspace-previous";
            "Mod+Ctrl+Page_Down" = "column-move-to-workspace-next";
            "Mod+Ctrl+Page_Up" = "column-move-to-workspace-previous";
            "Mod+Ctrl+U" = "column-move-to-workspace-next";
            "Mod+Ctrl+I" = "column-move-to-workspace-previous";
            "Mod+Shift+Page_Down" = "workspace-move-down";
            "Mod+Shift+Page_Up" = "workspace-move-up";
            "Mod+Shift+U" = "workspace-move-down";
            "Mod+Shift+I" = "workspace-move-up";

            "Mod+WheelDown" = {
              action = "workspace-next";
              cooldown_ms = 150;
            };
            "Mod+WheelUp" = {
              action = "workspace-previous";
              cooldown_ms = 150;
            };
            "Mod+Ctrl+WheelDown" = {
              action = "column-move-to-workspace-next";
              cooldown_ms = 150;
            };
            "Mod+Ctrl+WheelUp" = {
              action = "column-move-to-workspace-previous";
              cooldown_ms = 150;
            };
            "Mod+WheelRight" = "window-focus-right";
            "Mod+WheelLeft" = "window-focus-left";
            "Mod+Ctrl+WheelRight" = "column-move-right";
            "Mod+Ctrl+WheelLeft" = "column-move-left";
            "Mod+Shift+WheelDown" = "window-focus-right";
            "Mod+Shift+WheelUp" = "window-focus-left";
            "Mod+Ctrl+Shift+WheelDown" = "column-move-right";
            "Mod+Ctrl+Shift+WheelUp" = "column-move-left";

            # Columns.
            "Mod+bracketleft" = "window-consume-or-expel-left";
            "Mod+bracketright" = "window-consume-or-expel-right";
            "Mod+Ctrl+Comma" = "window-consume-from-right";

            "Mod+Ctrl+R" = "window-cycle-primary-extent";
            "Ctrl+Shift+R" = "window-cycle-primary-extent-back";
            "Mod+Ctrl+Minus" = "window-modify-primary-extent -0.1";
            "Mod+Ctrl+Equal" = "window-modify-primary-extent +0.1";
            "Mod+Ctrl+Shift+Minus" = "window-modify-secondary-extent -0.1";
            "Mod+Ctrl+Shift+Equal" = "window-modify-secondary-extent +0.1";

            "Mod+Ctrl+F" = once "window-toggle-maximize";
            "Mod+Ctrl+Shift+F" = once "window-toggle-fullscreen";
            "Mod+Ctrl+M" = once "window-toggle-maximize-to-edges";
            "Mod+Shift+C" = "column-center";

            "Mod+Ctrl+V" = once "window-toggle-floating";
            "Mod+Shift+V" = once "window-focus-switch-floating";
            "Mod+Ctrl+W" = once "column-toggle-tabbed";

            # Screenshots through Noctalia, as under niri.
            "Mod+Shift+3" = once (msg [ "screenshot-fullscreen" ]);
            "Mod+Shift+4" = once (msg [
              "screenshot-region"
              "--annotate"
            ]);
            "Mod+Shift+5" = once (msg [ "screenshot-annotate" ]);
            "Print" = once (msg [ "screenshot-region" ]);
            "Ctrl+Print" = once (msg [ "screenshot-fullscreen" ]);
            "Alt+Print" = once (msg [ "screenshot-window" ]);

            # Delayed, so the key release does not wake the screens again.
            "Mod+Shift+P" = once "spawn sleep 0.5 && umbriel msg dpms-off";
          };

          window_rule = [
            {
              match.app_id = appIds browsers;
              default_workspace = "udforskning";
            }
            {
              match.app_id = appIds [
                "firefox"
                "dev\\.zed\\.Zed"
                "jetbrains-phpstorm"
                "com\\.mitchellh\\.ghostty"
                "herdr-app"
              ];
              default_workspace = "kodning";
            }
            # Two-thirds wide: the widest preset that still leaves room beside
            # it, so Mod+Ctrl+R steps straight up to full width.
            {
              match.app_id = appIds (
                browsers
                ++ [
                  "firefox"
                  "com\\.mitchellh\\.ghostty"
                ]
              );
              default_scrolling_extent = 0.66667;
            }
            {
              match.app_id = appIds [ "org\\.jellyfin\\.JellyfinDesktop" ];
              default_fullscreen = true;
            }
            # Work communication on "officin", private chat on "snak".
            {
              match.app_id = appIds [
                "(org\\.zulip\\.)?[Zz]ulip"
                "FFPWA-04334C99A477587D3281AF14B9" # Gmail
                "FFPWA-03FC2FDD27CF6643318BDF96EE" # Google Calendar
              ];
              default_workspace = "officin";
            }
            {
              match.app_id = appIds [ "thunderbird" ];
              default_workspace = "officin";
              default_maximize = true;
            }
            {
              match.app_id = appIds [
                "signal"
                "(com\\.rtosta\\.)?[Zz]ap[Zz]ap"
                "[Pp]roton-mail"
                "FFPWA-00A03CA47A3AD2E5D322D9B008" # Messenger
              ];
              default_workspace = "snak";
            }
            # Credentials are blanked in screenshots and screencasts alike.
            {
              match.app_id = appIds [
                "1password"
                "(org\\.kde\\.)?kwalletmanager.*"
                "org\\.keepassxc\\.KeePassXC"
                "org\\.gnome\\.World\\.Secrets"
              ];
              block_capture = true;
            }
            # Scratchpads. 1Password's Quick Access popup is left alone, so it
            # still appears where it is summoned.
            {
              match.app_id = appIds [ "1password" ];
              match.title = "^(?!Quick Access)";
              default_scratchpad = "1password";
            }
            {
              match.app_id = appIds [ "sonora" ];
              default_scratchpad = "sonora";
            }
            # From Umbriel's packaged config, which this file replaces.
            {
              match.app_id = "^dev\\.noctalia\\.(Noctalia|UmbrielSharePicker|UmbrielShortcuts)$";
              default_floating = true;
            }
            {
              match.title = "^(Picture-in-Picture|Picture in picture)$";
              default_floating = true;
              default_maximize = false;
              default_position = {
                x = 20;
                y = 20;
                anchor = "bottom_right";
              };
            }
          ];

          # Blur behind Noctalia's bar and panels, as in Umbriel's packaged
          # config. The bar keeps the cached wallpaper blur; panels and the
          # like open over windows, so they blur the live content behind them.
          layer_rule = [
            {
              match.namespace = "^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd|desktop-widget-[^\"]*)$";
              blur = true;
              blur_ignore_alpha = 0.4;
              blur_popups = true;
            }
            {
              match.namespace = "^noctalia-(notification|dock|panel|attached-panel|osd)$";
              blur_optimized = false;
            }
          ];
        };
      };
    };
}
