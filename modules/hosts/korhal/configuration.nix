{ self, inputs, ... }:
{
  flake.darwinModules.korhalConfiguration =
    { pkgs, ... }:
    {
      imports = [
        inputs.home-manager.darwinModules.default
        self.darwinModules.localdev
        self.darwinModules.macOSDesktop
      ];

      nixpkgs.hostPlatform = "aarch64-darwin";

      # Same as the NixOS hosts do in modules/features/common/nixos.nix.
      nixpkgs.config.allowUnfree = true;
      nixpkgs.overlays = builtins.attrValues self.overlays;

      # Nix here is Determinate Nix, which owns the daemon, /etc/nix/nix.conf and
      # the nixbld users. Its nix-darwin module (see default.nix) turns off
      # nix-darwin's own Nix management, and extra Nix settings go in
      # /etc/nix/nix.custom.conf through determinateNix.customSettings.

      networking.hostName = "korhal";
      networking.computerName = "Korhal";

      # Which user the `system.defaults` and other per-user settings apply to.
      system.primaryUser = "mikl";

      # Makes the Nix fish a permissible login shell, listed in /etc/shells.
      programs.fish.enable = true;
      environment.shells = [ pkgs.fish ];

      # nix-darwin copies .app bundles from system packages into
      # /Applications/Nix Apps. home-manager does not: linkApps is off at
      # stateVersion 25.11. The same package is in the user profile so
      # herdr-app is on PATH.
      environment.systemPackages = [ pkgs.herdr-desktop ];

      # Listing mikl in knownUsers lets nix-darwin set the login shell, so it
      # does not have to be done by hand with chsh. It also means the uid has to
      # match the account, otherwise activation skips the user with a warning.
      # Dropping the user from users.users while leaving it here would delete the
      # account, but system.primaryUser above makes that an evaluation error.
      users.knownUsers = [ "mikl" ];

      users.users.mikl = {
        uid = 502;
        home = "/Users/mikl";
        shell = pkgs.fish;
      };

      # Firefox itself is installed by hand, but on macOS it reads enterprise
      # policies from the org.mozilla.firefox defaults domain, once
      # EnterprisePoliciesEnabled is set. Same policy as the NixOS
      # browsersFirefox module: no "make Firefox your default browser" nag.
      system.defaults.CustomUserPreferences."org.mozilla.firefox" = {
        EnterprisePoliciesEnabled = true;
        DontCheckDefaultBrowser = true;
      };

      home-manager.users.mikl = self.homeModules.korhalHomeManager;

      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;
      home-manager.backupFileExtension = "bak";

      # Whatever is not reasonably available from nixpkgs. Cleanup is
      # “uninstall”, so Nix owns the Homebrew package set: activation removes
      # any formula or cask not listed here (caches and app data are kept).
      homebrew = {
        enable = true;

        onActivation = {
          autoUpdate = false;
          cleanup = "uninstall";
          upgrade = false;
        };

        taps = [
          "textfuel/tap"
          "uselagoon/lagoon-cli"
        ];

        brews = [
          # Not packaged in nixpkgs.
          "asimov"
          "textfuel/tap/lazyjira"
          "uselagoon/lagoon-cli/lagoon"
        ];

        casks = [
          # Fonts not packaged in nixpkgs.
          "font-playwrite-dk-loopet"
          "font-strichpunkt-sans"
        ];
      };

      # Used to determine which nix-darwin defaults apply. Leave it alone.
      system.stateVersion = 7;
    };
}
