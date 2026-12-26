{
  description = "Nix setup by Mikkel T. Hoegh";

  # devenv and Sonora publish their builds to these caches; Sonora's stable
  # branch only moves once that release is in the cache. An input's own
  # nixConfig is ignored, so the substituters have to be named on this flake
  # for the switch that first adds them. The daemon keeps trusting them
  # afterwards via the localdev and sonora NixOS modules.
  nixConfig = {
    extra-substituters = [
      "https://devenv.cachix.org"
      "https://sonora.cachix.org"
    ];
    extra-trusted-public-keys = [
      "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
      "sonora.cachix.org-1:qbPeDsvZPbwUWHpQS5Oe0bjz5oHAVscHem+MCzwrc9Q="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";

    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/*";

    # devenv from upstream rather than nixpkgs, whose build of devenv's Nix
    # fork broke when nixpkgs moved to libgit2 2.0. Its nixpkgs input is
    # left alone so the build matches devenv's cache.
    devenv.url = "github:cachix/devenv/latest";

    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Secure Boot for NixOS. Pinned to a release tag, as upstream recommends.
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        # Only used by its own checks and dev shell.
        pre-commit.follows = "";
      };
    };

    marskal-terminal = {
      url = "github:marskal/marskal?dir=clients/terminal";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # The nix-darwin and nixpkgs branches must correspond: “master” pairs with
    # unstable nixpkgs, “nix-darwin-YY.MM” with the matching release branch.
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Private modules, kept out of this public repo. Only Tarsonis and
    # Helios use it, and inputs are fetched lazily, so the rest of the
    # flake still evaluates without access to it.
    nix-weiter = {
      url = "git+ssh://forgejo@gitte.hoegh.digital/mikl/nix-weiter.git";
      inputs = {
        flake-parts.follows = "flake-parts";
        import-tree.follows = "import-tree";
      };
    };

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nvf = {
      url = "github:NotAShelf/nvf";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        # Only used by its default.nix shim, never by the flake.
        flake-compat.follows = "";
      };
    };

    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # Native music client. Not in nixpkgs. Its nixpkgs input is left alone:
    # the published binary is patched against it, and following ours would
    # miss the cache above.
    sonora.url = "github:sonorahq/sonora/stable";

    # Zed’s Delta, a multiplayer environment for coding with agents. Not to
    # be confused with git-delta, which is why the git module renames that.
    zed-delta = {
      url = "github:zed-industries/delta-nix";
      # Delta loads the host’s Mesa, so it must share our glibc.
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake/beta";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
