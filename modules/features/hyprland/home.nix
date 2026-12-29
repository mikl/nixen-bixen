/**
  Hyprland config that mirrors the niri setup: a scrolling layout of columns,
  workspaces stacked vertically, Noctalia as the shell, and the same window
  placement and key bindings wherever Hyprland has an equivalent.

  Hyprland 0.57 is configured in Lua (~/.config/hypr/hyprland.lua). The API
  is described by the stubs at share/hypr/stubs/hl.meta.lua in the package.

  What does not carry over from niri:
  - The overview (Mod+Ctrl+O) and the hotkey overlay: Hyprland has neither.
  - Reordering workspaces (Mod+Shift+U/I) and first/last column (Mod+Home/
    End): no dispatcher for them.
  - Blocking windows from screenshots: Hyprland's no_screen_share only covers
    screencasts. Password managers are therefore blanked in screencasts but
    can still be screenshotted.
  - Mod+Escape (inhibit-shortcuts toggle) and Mod+Shift+V (switch between
    floating and tiling): no equivalent dispatcher.
*/
{ ... }:
{
  flake.homeModules.hyprlandHomeManager =
    {
      pkgs,
      lib,
      config,
      osConfig ? null,
      ...
    }:
    let
      noctaliaBin = lib.getExe pkgs.noctalia;

      # A Lua string literal running `noctalia msg <args>`.
      msg = args: ''"${noctaliaBin} msg ${lib.concatStringsSep " " args}"'';

      # Same workspaces as niri, in the same order. Hyprland has no named
      # workspaces that also take part in relative navigation (named ones get
      # negative IDs), so these are workspaces 1–4 carrying a default name.
      # Mod+1..4 and Mod+U/I then behave as they do under niri.
      workspaceNames = [
        "udforskning"
        "kodning"
        "officin"
        "snak"
      ];

      # The keymap comes from services.xserver.xkb, like niri reads it from
      # locale1. Hyprland does not consult locale1, so it is passed in here.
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

      # See xwaylandDpi in the niri feature. Hyprland's XWayland is drawn at
      # scale 1 here too (force_zero_scaling below), so X11 apps need the same
      # hint to scale themselves.
      xwaylandDpi = pkgs.writeShellApplication {
        name = "hyprland-xwayland-dpi";
        runtimeInputs = [
          pkgs.xrdb
          pkgs.coreutils
        ];
        text = ''
          for _ in $(seq 30); do
              if printf 'Xft.dpi: 192\n' | xrdb -merge 2>/dev/null; then
                  exit 0
              fi
              sleep 1
          done
          echo "hyprland-xwayland-dpi: no X server on ''${DISPLAY:-unset}" >&2
          exit 1
        '';
      };

      luaList = xs: "{ " + lib.concatMapStringsSep ", " (x: ''"${x}"'') xs + " }";
    in
    {
      options.local.hyprland.monitors = lib.mkOption {
        type = lib.types.lines;
        default = "";
        example = ''
          hl.monitor({ output = "eDP-1", mode = "preferred", scale = 2 })
        '';
        description = ''
          Host-specific hl.monitor() calls, spliced into hyprland.lua. The
          Hyprland counterpart of local.niri.outputs.
        '';
      };

      options.local.hyprland.extraConfig = lib.mkOption {
        type = lib.types.lines;
        default = "";
        description = ''
          Host-specific Lua appended to hyprland.lua, for rules that name an
          output. The Hyprland counterpart of local.niri.extraConfig.
        '';
      };

      config = {
        home.packages = [ pkgs.hyprland ]; # hyprctl outside the session

        # Run ~/.config/autostart and /etc/xdg/autostart (1Password, Proton
        # Mail Bridge and the rest). niri.service pulls this target in itself;
        # Hyprland's session target does not, and the target refuses a plain
        # `systemctl --user start` (RefuseManualStart), so it has to be wanted
        # by something. A drop-in leaves the packaged unit in charge.
        xdg.configFile."systemd/user/hyprland-session.target.d/autostart.conf".text = ''
          [Unit]
          Wants=xdg-desktop-autostart.target
        '';

        xdg.configFile."hypr/hyprland.lua".text = ''
          -- Generated from modules/features/hyprland/home.nix. Edits here are
          -- lost on the next home-manager switch.

          local noctalia = "${noctaliaBin}"
          local workspaces = ${luaList workspaceNames}

          ---------------------------------------------------------------
          -- Monitors
          ---------------------------------------------------------------

          -- Fallback for anything the host does not name.
          hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

          ${config.local.hyprland.monitors}

          ---------------------------------------------------------------
          -- Environment and autostart
          ---------------------------------------------------------------

          hl.env("XCURSOR_THEME", "breeze_cursors")
          hl.env("XCURSOR_SIZE", "48")

          -- Login autostart opens a dozen windows; the focus hook under
          -- Window rules leaves them where the rules put them until this
          -- goes true. A config reload re-runs this file without
          -- hyprland.start, so it starts out true.
          local session_settled = true

          hl.on("hyprland.start", function()
              session_settled = false
              hl.timer(function() session_settled = true end, { timeout = 60000, type = "oneshot" })
              -- XDG autostart comes from hyprland-session.target; see the
              -- drop-in in this module.
              hl.exec_cmd(noctalia)
              hl.exec_cmd("${lib.getExe xwaylandDpi}")
              hl.exec_cmd("hyprctl setcursor breeze_cursors 48")
          end)

          ---------------------------------------------------------------
          -- Workspaces
          ---------------------------------------------------------------

          for i, name in ipairs(workspaces) do
              hl.workspace_rule({ workspace = tostring(i), default_name = name, persistent = true })
          end

          -- Counterpart of niri-arrange-displays: keep the named workspaces
          -- on the main (external) screen, whichever one is attached, and
          -- switch off the dead second tile of the Studio Display.
          local function is_internal(m)
              return m.name:match("^eDP%-") or m.name:match("^LVDS") or m.name:match("^DSI%-")
          end

          -- A tiled display (the 5K Studio Display) shows up as two
          -- connectors with identical descriptions. Keep the first, disable
          -- the rest, but never the last screen standing.
          local function prune_ghosts()
              local seen, enabled = {}, 0
              for _, m in ipairs(hl.get_monitors()) do
                  if m.enabled then enabled = enabled + 1 end
              end
              for _, m in ipairs(hl.get_monitors()) do
                  if m.enabled and not is_internal(m) then
                      if seen[m.description] and enabled > 1 then
                          hl.monitor({ output = m.name, disabled = true })
                          enabled = enabled - 1
                      else
                          seen[m.description] = true
                      end
                  end
              end
          end

          local function place_workspaces()
              local main
              for _, m in ipairs(hl.get_monitors()) do
                  if m.enabled and not is_internal(m) then
                      main = m
                      break
                  end
              end
              if not main then return end

              for i = 1, #workspaces do
                  -- Pin the rule as well as moving the workspace. A
                  -- persistent rule without a monitor means "the focused
                  -- monitor" to Hyprland, which re-applies it on monitor
                  -- connect and whenever the scrolling layout leaves
                  -- fullscreen or maximised, dragging every named workspace
                  -- to whichever screen has focus. A rule naming a monitor
                  -- that has gone is skipped, so unplugging still falls back
                  -- to the panel.
                  hl.workspace_rule({ workspace = tostring(i), monitor = main.name })
                  local ws = hl.get_workspace(i)
                  if ws and ws.monitor and ws.monitor.name ~= main.name then
                      hl.dispatch(hl.dsp.workspace.move({ workspace = i, monitor = main.name }))
                  end
              end
          end

          local function arrange_displays()
              prune_ghosts()
              place_workspaces()
          end

          hl.on("hyprland.start", arrange_displays)
          hl.on("monitor.added", arrange_displays)
          hl.on("monitor.removed", place_workspaces)

          ---------------------------------------------------------------
          -- Look and layout
          ---------------------------------------------------------------

          hl.config({
              general = {
                  -- niri's `gaps 12` is the space between two windows and
                  -- between a window and the screen edge alike.
                  gaps_in = 6,
                  gaps_out = 12,
                  border_size = 2,
                  col = {
                      active_border = "rgb(3daee9)",
                      inactive_border = "rgb(4d4d4d)",
                  },
                  layout = "scrolling",
              },

              decoration = {
                  -- Matches Noctalia's background_radius.
                  rounding = 12,
                  shadow = {
                      enabled = true,
                      range = 30,
                      render_power = 2,
                      offset = "0 5",
                      color = 0x77000000,
                  },
                  -- Blur behind Noctalia's bar and panels only (the layer
                  -- rules below); windows opt out with no_blur, since
                  -- re-blurring a translucent window across the 6K panel
                  -- every frame is what the integrated GPU cannot afford.
                  -- xray blurs only the wallpaper behind the bar, which
                  -- Hyprland renders once and caches.
                  blur = {
                      enabled = true,
                      size = 8,
                      passes = 2,
                      new_optimizations = true,
                      xray = true,
                      special = false,
                      popups = false,
                  },
              },

              scrolling = {
                  column_width = 0.5,
                  explicit_column_widths = "0.33333, 0.5, 0.66667, 1.0",
                  -- niri's center-focused-column "never": scroll only as
                  -- far as needed to bring the column into view.
                  focus_fit_method = 1,
                  fullscreen_on_one_column = false,
                  wrap_focus = false,
                  wrap_swapcol = false,
                  direction = "right",
              },

              input = {
                  kb_layout = "${xkb.layout}",
                  kb_variant = "${xkb.variant}",
                  kb_model = "${xkb.model}",
                  kb_options = "${xkb.options}",
                  numlock_by_default = true,
                  follow_mouse = 1,
                  touchpad = {
                      natural_scroll = true,
                      tap_to_click = true,
                      tap_button_map = "lrm",
                      clickfinger_behavior = true,
                      drag_lock = 1,
                      disable_while_typing = true,
                  },
              },

              xwayland = {
                  force_zero_scaling = true,
              },

              gestures = {
                  -- Count empty workspaces too, like Mod+U/I (r+1) do, so
                  -- swiping past the last workspace opens an empty one.
                  workspace_swipe_use_r = true,

                  -- Closer to niri's feel. By default a swipe has to cover
                  -- half of 300 px, or be flicked at 30 px per tick, before
                  -- it switches. A shorter swipe, a quarter of the way, or a
                  -- gentler flick now does it.
                  workspace_swipe_distance = 200,
                  workspace_swipe_cancel_ratio = 0.25,
                  workspace_swipe_min_speed_to_force = 10,
              },

              render = {
                  -- The default, "ignore", hands a fullscreen window to the
                  -- screen unconverted (direct scanout), so fullscreen video
                  -- on a wide-gamut monitor comes out oversaturated. "always"
                  -- converts it with the display's colour matrix instead,
                  -- which keeps direct scanout and gets the colours right.
                  non_shader_cm = 1,
              },

              -- Switching workspace puts an open scratchpad away.
              binds = { hide_special_on_workspace_change = true },

              misc = {
                  -- Launching a single-instance app that is already running
                  -- (1Password, say) makes the running copy ask to be
                  -- activated. Hyprland ignores that by default and only
                  -- marks the window urgent; niri focuses it.
                  focus_on_activate = true,
                  -- A scratchpad closes with its last window rather than
                  -- leaving an empty overlay on screen.
                  close_special_on_empty = true,
                  force_default_wallpaper = 0,
                  disable_hyprland_logo = true,
              },
          })

          -- niri's touchpad gestures: three fingers sideways scroll the
          -- columns, three fingers up or down switch workspace. The swipe
          -- goes vertical because the workspaces animation is slidevert.
          --
          -- scroll_move has no distance or threshold settings; its momentum
          -- (a quarter of the release speed, at most two screen widths) is
          -- fixed in Hyprland. `scale` multiplies the finger movement, and
          -- the release speed with it, so it is the one knob for both. At
          -- 1:1 the 3008-px-wide ProArt takes a lot of swiping, and a short
          -- swipe snaps back to the column it started from.
          hl.gesture({ fingers = 3, direction = "horizontal", action = "scroll_move", scale = 1.5 })
          hl.gesture({ fingers = 3, direction = "vertical", action = "workspace" })

          -- Workspaces slide vertically, as they sit in niri.
          hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1}, {0.32, 1} } })
          hl.animation({ leaf = "workspaces", enabled = true, speed = 4, bezier = "easeOutQuint", style = "slidevert" })
          hl.animation({ leaf = "windows", enabled = true, speed = 4, bezier = "easeOutQuint" })

          ---------------------------------------------------------------
          -- Window rules (translated from the niri feature)
          ---------------------------------------------------------------

          -- Hyprland matches regexes against the whole string, so prefix
          -- matches from the niri rules gain a trailing .*.
          local function rule(name, classes, effects)
              for i, class in ipairs(classes) do
                  local spec = { name = name .. "-" .. i, match = { class = class } }
                  for k, v in pairs(effects) do spec[k] = v end
                  hl.window_rule(spec)
              end
          end

          rule("browsers", {
              "(?i)zen.*", "(?i)vivaldi.*", "(?i)chromium(-browser)?",
          }, { workspace = "1 silent" })

          rule("coding", {
              "(?i)firefox", "(?i)dev\\.zed\\.zed", "(?i)jetbrains-phpstorm",
              "(?i)com\\.mitchellh\\.ghostty", "(?i)herdr-app",
          }, { workspace = "2 silent" })

          -- Two-thirds wide, and not maximized on request (see the niri
          -- feature for why Ghostty and the browsers ask).
          rule("wide", {
              "(?i)com\\.mitchellh\\.ghostty", "(?i)zen.*", "(?i)vivaldi.*",
              "(?i)chromium(-browser)?", "(?i)firefox",
          }, { scrolling_width = 0.66667, suppress_event = "maximize" })

          rule("jellyfin", { "(?i)org\\.jellyfin\\.JellyfinDesktop" }, { fullscreen = true })

          -- Work communication on "officin", private chat on "snak".
          rule("officin", {
              "(?i)(org\\.zulip\\.)?zulip",
              "FFPWA-04334C99A477587D3281AF14B9", -- Gmail
              "FFPWA-03FC2FDD27CF6643318BDF96EE", -- Google Calendar
          }, { workspace = "3 silent" })

          rule("thunderbird", { "(?i)thunderbird" }, { workspace = "3 silent", scrolling_width = 1.0 })

          rule("snak", {
              "(?i)signal", "(?i)(com\\.rtosta\\.)?zapzap", "(?i)proton-mail",
              "FFPWA-00A03CA47A3AD2E5D322D9B008", -- Messenger
          }, { workspace = "4 silent" })

          -- Credentials, mail and chat are blacked out in screencasts.
          rule("no-screencast", {
              "(?i)(com\\.onepassword\\.)?(1|one)password", "(?i)(org\\.kde\\.)?kwalletmanager.*",
              "(?i)org\\.keepassxc\\.KeePassXC", "(?i)org\\.gnome\\.World\\.Secrets",
              "(?i)thunderbird", "(?i)proton-mail", "(?i)ch\\.proton\\.bridge-gui",
              "(?i)signal", "(?i)(org\\.zulip\\.)?zulip", "(?i)(com\\.rtosta\\.)?zapzap",
              "FFPWA-04334C99A477587D3281AF14B9", "FFPWA-00A03CA47A3AD2E5D322D9B008",
          }, { no_screen_share = true })

          hl.window_rule({
              name = "pip",
              match = { class = "(?i)(.*firefox|zen.*)", title = "Picture-in-Picture" },
              float = true,
          })

          -- Scratchpads: apps that belong to no workspace, reached by
          -- Super+Tab, the launcher, the tray or their own key. Each gets a
          -- special workspace that slides in over the current one. A
          -- floating, centred window suits an overlay better than a
          -- scrolling column. 1Password's Quick Access popup is left alone,
          -- so it still appears where it is summoned.
          --
          -- The rule files windows away silently, and the hooks below then
          -- bring the scratchpad forward whenever one of its windows opens,
          -- takes focus or asks for attention, so a 1Password authorisation
          -- prompt shows up by itself rather than waiting behind a hidden
          -- overlay.
          local scratchpads = {}
          local function scratchpad(name, match)
              scratchpads["special:" .. name] = name
              hl.window_rule({
                  name = "scratch-" .. name, match = match,
                  workspace = "special:" .. name .. " silent",
                  float = true, center = true, size = "monitor_w*0.5 monitor_h*0.7",
              })
          end
          scratchpad("1password", {
              class = "(?i)(com\\.onepassword\\.)?(1|one)password",
              title = "negative:Quick Access.*",
          })
          scratchpad("sonora", { class = "(?i)sonora" })

          local function show_scratchpad(w)
              local ws = w and w.workspace
              local name = ws and scratchpads[ws.name]
              if not name then return end
              local shown = hl.get_active_special_workspace()
              if shown and shown.name == ws.name then return end
              hl.dispatch(hl.dsp.workspace.toggle_special(name))
          end
          hl.on("window.open", show_scratchpad)
          hl.on("window.active", show_scratchpad)
          hl.on("window.urgent", show_scratchpad)

          -- The workspace rules above file windows away silently, so that
          -- autostart does not drag the view around at login. Outside
          -- that, a window opening on a workspace out of sight was just
          -- launched, and should be followed there; otherwise launching
          -- Gmail from workspace 1 looks like nothing happened.
          hl.on("window.open", function(w)
              local ws = w and w.workspace
              if not session_settled or not ws or ws.special or ws.active then return end
              hl.dispatch(hl.dsp.focus({ window = w }))
          end)

          -- A click beside a scratchpad's window puts it away. Such a click
          -- does nothing otherwise (the special workspace keeps it from
          -- reaching the windows underneath), so the bind can let every
          -- click through and act only on the ones that miss.
          hl.bind("mouse:272", function()
              local mon = hl.get_monitor_at_cursor()
              local shown = mon and hl.get_active_special_workspace(mon)
              local name = shown and scratchpads[shown.name]
              if not name then return end
              local c = hl.get_cursor_pos()
              for _, w in ipairs(hl.get_windows()) do
                  if w.workspace and w.workspace.name == shown.name
                      and c.x >= w.at.x and c.x < w.at.x + w.size.x
                      and c.y >= w.at.y and c.y < w.at.y + w.size.y then
                      return
                  end
              end
              hl.dispatch(hl.dsp.workspace.toggle_special(name))
          end, { non_consuming = true })

          -- The scratchpad's key toggles it, or launches the app when it has
          -- no window open (1Password in the tray hands its window back on
          -- a second launch, and the open hook then shows it).
          local function summon(name, cmd)
              return function()
                  for _, w in ipairs(hl.get_windows()) do
                      if w.workspace and w.workspace.name == "special:" .. name then
                          hl.dispatch(hl.dsp.workspace.toggle_special(name))
                          return
                      end
                  end
                  hl.dispatch(hl.dsp.exec_cmd(cmd))
              end
          end

          -- Anything fullscreen keeps the screen awake: Jellyfin, video in a
          -- browser, games. Noctalia's idle timer honours the inhibitor.
          hl.window_rule({ name = "idle-fullscreen", match = { class = ".*" }, idle_inhibit = "fullscreen" })

          -- Blur is for Noctalia's surfaces, not windows. ignore_alpha keeps
          -- it out of their transparent shadow margins, which would
          -- otherwise show as a blurred rectangle around each panel.
          hl.window_rule({ name = "no-window-blur", match = { class = ".*" }, no_blur = true })
          hl.layer_rule({ name = "noctalia-blur", match = { namespace = "noctalia-.*" }, blur = true, ignore_alpha = 0.5 })
          hl.layer_rule({ name = "noctalia-wallpaper-noblur", match = { namespace = "noctalia-wallpaper" }, blur = false })

          ---------------------------------------------------------------
          -- Key bindings (niri's, as far as they translate)
          ---------------------------------------------------------------

          local function bind(keys, dsp, opts) hl.bind(keys, dsp, opts) end
          local function exec(cmd) return hl.dsp.exec_cmd(cmd) end
          local media = { locked = true, repeating = true }

          -- Programs and Noctalia panels.
          bind("SUPER + CTRL + T", exec("ghostty"))
          bind("SUPER + CTRL + E", exec("luciole"))
          bind("SUPER + CTRL + D", exec(${
            msg [
              "panel-toggle"
              "launcher"
            ]
          }))
          bind("SUPER + space", exec(${
            msg [
              "panel-toggle"
              "launcher"
            ]
          }))
          bind("SUPER + ALT + V", exec(${
            msg [
              "panel-toggle"
              "clipboard"
            ]
          }))
          bind("SUPER + CTRL + A", exec(${
            msg [
              "panel-toggle"
              "control-center"
              "home"
            ]
          }))
          bind("SUPER + CTRL + N", exec(${
            msg [
              "panel-toggle"
              "control-center"
              "notifications"
            ]
          }))
          bind("SUPER + CTRL + SHIFT + W", exec(${
            msg [
              "panel-toggle"
              "wallpaper"
            ]
          }))
          bind("SUPER + Tab", exec(${msg [ "window-switcher" ]}))
          bind("SUPER + P", summon("1password", "1password"))
          bind("SUPER + M", summon("sonora", "sonora"))
          bind("SUPER + SHIFT + comma", exec(${msg [ "settings-toggle" ]}))
          bind("SUPER + CTRL + B", exec(${msg [ "bar-toggle" ]}))
          bind("SUPER + SHIFT + A", exec(${msg [ "caffeine-toggle" ]}))

          -- Session.
          bind("SUPER + CTRL + Q", exec(${
            msg [
              "session"
              "lock"
            ]
          }))
          bind("SUPER + ALT + L", exec(${
            msg [
              "session"
              "lock"
            ]
          }))
          bind("CTRL + ALT + Delete", hl.dsp.exit())
          bind("SUPER + SHIFT + E", hl.dsp.exit())

          -- Volume, brightness, media.
          bind("XF86AudioRaiseVolume", exec(${msg [ "volume-up" ]}), media)
          bind("XF86AudioLowerVolume", exec(${msg [ "volume-down" ]}), media)
          bind("XF86AudioMute", exec(${msg [ "volume-mute" ]}), { locked = true })
          bind("XF86AudioMicMute", exec(${msg [ "mic-mute" ]}), { locked = true })
          bind("XF86MonBrightnessUp", exec(${msg [ "brightness-up" ]}), media)
          bind("XF86MonBrightnessDown", exec(${msg [ "brightness-down" ]}), media)
          bind("XF86AudioPlay", exec("playerctl play-pause"), { locked = true })
          bind("XF86AudioPrev", exec("playerctl previous"), { locked = true })
          bind("XF86AudioNext", exec("playerctl next"), { locked = true })

          bind("SUPER + Q", hl.dsp.window.close())

          -- Focus and move: left/right between columns, up/down within one.
          for _, k in ipairs({ { "left", "h" }, { "right", "l" } }) do
              local dir = k[1]
              local short = dir == "left" and "l" or "r"
              for _, key in ipairs({ k[1], k[2] }) do
                  bind("SUPER + " .. key, hl.dsp.focus({ direction = dir }))
                  bind("SUPER + CTRL + " .. key, hl.dsp.layout("swapcol " .. short))
                  bind("SUPER + SHIFT + " .. key, hl.dsp.focus({ monitor = short }))
              end
              bind("SUPER + SHIFT + CTRL + " .. k[1], hl.dsp.window.move({ monitor = short }))
          end
          for _, k in ipairs({ { "up", "k", "u" }, { "down", "j", "d" } }) do
              for _, key in ipairs({ k[1], k[2] }) do
                  bind("SUPER + " .. key, hl.dsp.focus({ direction = k[1] }))
                  bind("SUPER + CTRL + " .. key, hl.dsp.window.move({ direction = k[1] }))
                  bind("SUPER + SHIFT + " .. key, hl.dsp.focus({ monitor = k[3] }))
              end
              bind("SUPER + SHIFT + CTRL + " .. k[1], hl.dsp.window.move({ monitor = k[3] }))
          end

          -- Workspaces, stacked vertically. r+1 is the next workspace on this
          -- monitor, empty or not, so going down past the last one opens an
          -- empty workspace, as in niri.
          for _, key in ipairs({ "Page_Down", "U" }) do
              bind("SUPER + " .. key, hl.dsp.focus({ workspace = "r+1" }))
              bind("SUPER + CTRL + " .. key, hl.dsp.window.move({ workspace = "r+1" }))
          end
          for _, key in ipairs({ "Page_Up", "I" }) do
              bind("SUPER + " .. key, hl.dsp.focus({ workspace = "r-1" }))
              bind("SUPER + CTRL + " .. key, hl.dsp.window.move({ workspace = "r-1" }))
          end

          bind("SUPER + mouse_down", hl.dsp.focus({ workspace = "r+1" }))
          bind("SUPER + mouse_up", hl.dsp.focus({ workspace = "r-1" }))
          bind("SUPER + CTRL + mouse_down", hl.dsp.window.move({ workspace = "r+1" }))
          bind("SUPER + CTRL + mouse_up", hl.dsp.window.move({ workspace = "r-1" }))
          bind("SUPER + SHIFT + mouse_down", hl.dsp.layout("focus r"))
          bind("SUPER + SHIFT + mouse_up", hl.dsp.layout("focus l"))
          bind("SUPER + CTRL + SHIFT + mouse_down", hl.dsp.layout("swapcol r"))
          bind("SUPER + CTRL + SHIFT + mouse_up", hl.dsp.layout("swapcol l"))

          for i = 1, 9 do
              bind("SUPER + " .. i, hl.dsp.focus({ workspace = i }))
              bind("SUPER + CTRL + " .. i, hl.dsp.window.move({ workspace = i }))
          end

          -- Columns.
          bind("SUPER + bracketleft", hl.dsp.layout("consume_or_expel prev"))
          bind("SUPER + bracketright", hl.dsp.layout("consume_or_expel next"))
          bind("SUPER + CTRL + comma", hl.dsp.layout("consume"))
          bind("SUPER + CTRL + period", hl.dsp.layout("expel"))

          bind("SUPER + CTRL + R", hl.dsp.layout("colresize +conf"))
          bind("CTRL + SHIFT + R", hl.dsp.layout("colresize -conf"))
          bind("SUPER + CTRL + minus", hl.dsp.layout("colresize -0.1"))
          bind("SUPER + CTRL + equal", hl.dsp.layout("colresize +0.1"))
          bind("SUPER + CTRL + SHIFT + minus", hl.dsp.window.resize({ x = 0, y = -100, relative = true }))
          bind("SUPER + CTRL + SHIFT + equal", hl.dsp.window.resize({ x = 0, y = 100, relative = true }))

          bind("SUPER + CTRL + F", hl.dsp.layout("colresize 1.0"))
          bind("SUPER + CTRL + SHIFT + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
          bind("SUPER + CTRL + ALT + F", hl.dsp.layout("fit expand"))
          bind("SUPER + CTRL + M", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
          bind("SUPER + SHIFT + C", hl.dsp.layout("center"))
          bind("SUPER + CTRL + C", hl.dsp.layout("fit visible"))

          bind("SUPER + CTRL + V", hl.dsp.window.float({ action = "toggle" }))
          -- niri's tabbed column; the nearest Hyprland has is a group.
          bind("SUPER + CTRL + W", hl.dsp.group.toggle())

          local mouse_binds = {
              hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true }),
              hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true }),
          }

          -- Noctalia's Mod+Tab switcher stays up only while Super is held,
          -- so clicking a window in it is a Super+click, which the drag bind
          -- above would take before the switcher sees it. Stand the mouse
          -- binds down for as long as the switcher is mapped.
          local function set_mouse_binds(enabled)
              return function(layer)
                  if layer.namespace == "noctalia-window-switcher" then
                      for _, b in ipairs(mouse_binds) do b:set_enabled(enabled) end
                  end
              end
          end
          hl.on("layer.opened", set_mouse_binds(false))
          hl.on("layer.closed", set_mouse_binds(true))

          -- Screenshots through Noctalia, as under niri.
          bind("SUPER + SHIFT + 3", exec(${msg [ "screenshot-fullscreen" ]}))
          bind("SUPER + SHIFT + 4", exec(${
            msg [
              "screenshot-region"
              "--annotate"
            ]
          }))
          bind("SUPER + SHIFT + 5", exec(${msg [ "screenshot-annotate" ]}))
          bind("Print", exec(${msg [ "screenshot-region" ]}))
          bind("CTRL + Print", exec(${msg [ "screenshot-fullscreen" ]}))
          bind("ALT + Print", exec(${msg [ "screenshot-window" ]}))

          -- Delayed, so the key release does not wake the screens again.
          bind("SUPER + SHIFT + P", exec("sleep 0.5 && hyprctl dispatch 'hl.dsp.dpms({ action = \"off\" })'"))

          ${config.local.hyprland.extraConfig}
        '';
      };
    };
}
