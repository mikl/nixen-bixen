/**
  Eldritch Abyss for the Herdr desktop app, on the hosts that install it.
  The theme file is the app's to read; settings.json is the app's to rewrite,
  so activation only sets the `theme` key there. A theme chosen in Herdr's
  picker is a layout click and wins over that key.
*/
{ ... }:
{
  flake.homeModules.eldritchHerdr =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      theme = (import ./_palettes.nix).herdr;
      name = "Eldritch-Abyss";
      selectTheme = pkgs.writeShellScript "herdr-eldritch-theme" ''
        settings=${lib.escapeShellArg "${config.xdg.configHome}/herdr-app/settings.json"}
        if [[ -f $settings ]]; then
          tmp=$(mktemp)
          ${lib.getExe pkgs.jq} --arg theme ${name} '.theme = $theme' "$settings" > "$tmp"
          mv "$tmp" "$settings"
        else
          mkdir -p "$(dirname "$settings")"
          printf '%s\n' '{ "theme": "${name}" }' > "$settings"
        fi
      '';
    in
    {
      xdg.configFile."herdr-app/themes/${name}.json".text = builtins.toJSON theme;

      # After the theme file is linked. Herdr rewrites settings.json, so this
      # cannot be a managed file of its own.
      home.activation.herdrEldritchTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run ${selectTheme}
      '';
    };
}
