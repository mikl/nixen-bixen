{ ... }:
{
  flake.homeModules.ghosttyHomeConfig =
    { lib, pkgs, ... }:
    let
      # Nixpkgs has no Ghostty build for Darwin, so on macOS the application is
      # installed by other means and home manager only writes the configuration.
      # The bat and vim syntax files ship inside the package, so they go too.
      isDarwin = pkgs.stdenv.hostPlatform.isDarwin;

      # ANSI colours 0-7 in slot order; 8-15 are the bright set.
      ansiNames = [
        "black"
        "red"
        "green"
        "yellow"
        "blue"
        "magenta"
        "cyan"
        "white"
      ];
    in
    {
      programs.ghostty = {
        enable = true;
        package = lib.mkIf isDarwin null;
        enableFishIntegration = true;
        installBatSyntax = !isDarwin;
        installVimSyntax = !isDarwin;
        settings = {
          theme = "EldritchAbyss";
          background-blur = true;
          background-opacity = "1";
          font-family = "Iosevka Term Slab";
          font-size = 11;

          # Don’t ask before quitting, just quit.
          confirm-close-surface = false;
          notify-on-command-finish-action = "bell,notify";

          # Inherit working directory for splits only.
          window-inherit-working-directory = false;
          tab-inherit-working-directory = false;
          split-inherit-working-directory = true;

          # niri sizes the window: a window-rule gives it a 2/3-width column,
          # which a maximize request here would override.
          window-decoration = false;

          keybind = [
            # Make shift-insert do regular paste.
            "shift+insert=paste_from_clipboard"
            # macOS style keyboard shortcuts, which also match the macOS defaults.
            "super+a=select_all"
            "super+c=copy_to_clipboard"
            "super+d=new_split:right"
            "super+k=clear_screen"
            "super+n=new_window"
            "super+q=quit"
            "super+t=new_tab"
            "super+v=paste_from_clipboard"
            "super+w=close_surface"
            "super+zero=reset_font_size"
            "super+shift+[=previous_tab"
            "super+shift+]=next_tab"
          ];
        }
        // lib.optionalAttrs isDarwin {
          macos-icon = "retro";
          macos-non-native-fullscreen = true;
        }
        // lib.optionalAttrs (!isDarwin) {
          # Windowless fullscreen, essentially. macOS gets this from its own
          # non-native fullscreen instead.
          maximize = true;
          window-decoration = false;
        };
        themes = {
          # The darker Eldritch palette; see eldritch/_palettes.nix.
          # No space in the name: Home Manager validates each theme file with an
          # unquoted path, which a space splits in two.
          EldritchAbyss =
            let
              t = (import ../eldritch/_palettes.nix).abyssTerminal;
              hex = lib.removePrefix "#";
            in
            {
              background = hex t.background;
              foreground = hex t.foreground;
              cursor-color = hex t.cursor;
              cursor-text = hex t.cursorText;
              selection-background = hex t.selectionBackground;
              selection-foreground = hex t.selectionForeground;
              palette = lib.imap0 (i: colour: "${toString i}=${colour}") (
                map (name: t.normal.${name}) ansiNames ++ map (name: t.bright.${name}) ansiNames
              );
            };

          # Based on https://github.com/eldritch-theme/ghostty
          Eldritch = {
            background = "212337";
            cursor-color = "37f499";
            foreground = "ebfafa";
            palette = [
              "0=#21222c"
              "1=#f9515d"
              "2=#37f499"
              "3=#e9f941"
              "4=#9071f4"
              "5=#f265b5"
              "6=#04d1f9"
              "7=#ebfafa"
              "8=#7081d0"
              "9=#f16c75"
              "10=#69f8b3"
              "11=#f1fc79"
              "12=#a48cf2"
              "13=#fd92ce"
              "14=#66e4fd"
              "15=#ffffff"
            ];
            selection-background = "bf4f8e";
            selection-foreground = "ebfafa";
          };
        };
      };
    };
}
