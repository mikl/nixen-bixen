/**
  Eldritch palettes and the colour mappings built on them, shared by the KDE
  colour schemes, the Noctalia palette and the Ghostty theme so they cannot
  drift apart. Plain data: the leading underscore keeps import-tree from
  loading this as a flake module; import it by path.

  https://github.com/eldritch-theme/eldritch (SPEC.md)
*/
rec {
  # Eldritch palettes as `#RRGGBB`, matching the spec.
  palettes = {
    cthulhu = {
      background = "#212337"; # Sunken Depths Grey
      currentline = "#323449"; # Shallow Depths Grey
      surface = "#454759"; # Tidal Surface
      overlay = "#5b5c66"; # Murk Overlay
      foreground = "#ebfafa"; # Lighthouse White
      comment = "#7081d0"; # The Old One Purple
      cyan = "#04d1f9"; # Watery Tomb Blue
      green = "#37f499"; # Great Old One Green
      orange = "#f7c67f"; # Dreaming Orange
      pink = "#f265b5"; # Pustule Pink
      purple = "#a48cf2"; # Lovecraft Purple
      red = "#f16c75"; # R'lyeh' Red
      yellow = "#f1fc79"; # Gold of Yuggoth
    };
    abyss = {
      background = "#171928"; # Void Black
      currentline = "#252738"; # Deep Sea Grey
      surface = "#353746"; # Benthic Surface
      overlay = "#474852"; # Hadal Overlay
      foreground = "#d8e6e6"; # Pale Specter
      comment = "#506299"; # Forgotten Rune
      cyan = "#0396b3"; # Abyssal Teal
      green = "#2dcc82"; # Phosphor Green
      orange = "#d4a666"; # Amber Ichor
      pink = "#d154a1"; # Dreamrot Pink
      purple = "#8b75d9"; # Shadow Violet
      red = "#cc5860"; # Crimson Omen
      yellow = "#ccd663"; # Sulfur Yellow
    };
    dusk = {
      background = "#f0f3f4"; # Pale Shore
      currentline = "#e2e6e8"; # Coastal Mist
      surface = "#d5d9db"; # Tidal Flat
      overlay = "#c9cbcd"; # Dusk Haze
      foreground = "#1e2029"; # Abyssal Ink
      comment = "#5b73dc"; # Faded Rune
      cyan = "#0ad6ff"; # Twilight Teal
      green = "#38ff9f"; # Dusk Moss
      orange = "#ffaf4d"; # Ember Glow
      pink = "#fb5bb6"; # Fading Rose
      purple = "#8a69f7"; # Vesper Violet
      red = "#fb5b66"; # Dusk Crimson
      yellow = "#fff952"; # Last Light Yellow
    };
  };

  /**
    16-colour terminal for Abyss. Upstream only ports Cthulhu to terminals
    (eldritch-theme/ghostty), so this follows that port slot by slot with
    each Cthulhu colour swapped for its Abyss counterpart. The bright slots
    take Cthulhu's colours, which are the same hues one step lighter, as the
    spec asks of brights.
  */
  abyssTerminal =
    let
      a = palettes.abyss;
      c = palettes.cthulhu;
    in
    {
      background = a.background;
      foreground = a.foreground;
      cursor = a.green;
      cursorText = a.background;
      # Upstream selects in a deepened pink; Abyss's pink is that depth.
      selectionBackground = a.pink;
      selectionForeground = a.foreground;
      normal = {
        black = a.currentline;
        red = a.red;
        green = a.green;
        yellow = a.yellow;
        blue = a.purple;
        magenta = a.pink;
        cyan = a.cyan;
        white = a.foreground;
      };
      bright = {
        black = a.comment;
        red = c.red;
        green = c.green;
        yellow = c.yellow;
        blue = c.purple;
        magenta = c.pink;
        cyan = c.cyan;
        white = c.foreground;
      };
    };
}
