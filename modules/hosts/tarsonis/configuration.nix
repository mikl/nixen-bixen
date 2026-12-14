{ self, inputs, ... }:
{

  flake.nixosModules.tarsonisConfiguration =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    {
      # import any other modules from here
      imports = [
        inputs.nixos-hardware.nixosModules.framework-amd-ai-300-series
        inputs.home-manager.nixosModules.default # import official home-manager NixOS module
        inputs.ldddns.nixosModules.default
        inputs.nix-weiter.nixosModules.resticBackup
        self.nixosModules.browsersChromium
        self.nixosModules.browsersFirefox
        self.nixosModules.browsersPwas
        self.nixosModules.common
        self.nixosModules.en_DA_locale
        self.nixosModules.ergodoxResumeFix
        self.nixosModules.frameworkFingerprintResumeFix
        self.nixosModules.hyprlandConfiguration
        self.nixosModules.keyboard
        self.nixosModules.keydConfiguration
        self.nixosModules.localdev
        self.nixosModules.luksAutoLogin
        self.nixosModules.niriConfiguration
        self.nixosModules.nixOSWallpaper
        self.nixosModules.plymouthBoot
        self.nixosModules.sonora
        self.nixosModules.studioDisplayBrightness
        self.nixosModules.tailscaleConfiguration
        self.nixosModules.thunderboltRuntimePm
        self.nixosModules.waydroid
        self.nixosModules.tarsonisDisko
        self.nixosModules.tarsonisHardware
      ];

      # Bootloader.
      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;

      # Cap systemd-boot entries so /boot (a 1 GB ESP) cannot fill up: each
      # new kernel version costs ~88 MB of non-dedupable kernel + initrd.
      boot.loader.systemd-boot.configurationLimit = 20;
      # Use latest kernel.
      #
      # Reboot and poweroff hang here roughly five times in six: systemd
      # finishes cleanly, prints "Rebooting.", and then the kernel wedges in
      # device_shutdown() with PID 1 stuck in nhi_pci_remove() in the
      # thunderbolt module, waiting on a completion that never arrives.
      #
      # The cause is a domain reference leak when a DP tunnel is torn down
      # before its DPRX read finishes, which the Studio Display triggers on most
      # boots. Fixed upstream by "thunderbolt: Fix DP tunnel teardown while an
      # async DPRX read is running" (Sven Peter, v3, August 2026), applied to
      # thunderbolt.git/fixes and marked for stable — but absent from 7.2.2,
      # 7.2.5 and 7.2.6 alike, so there is no newer kernel to switch to.
      #
      # Backporting the six patches by hand does work, but costs a full local
      # kernel build on every version bump, and that is a poor trade for a hang
      # at shutdown. Deliberately left alone: it resolves itself once the
      # backport lands in a stable release.
      #
      # thunderboltRuntimePm is a separate fault and still earns its place.
      boot.kernelPackages = pkgs.linuxPackages_latest;

      # systemd arms the SP5100 hardware watchdog across a reboot and disarms it
      # once the reboot syscall lands, so a reboot that wedges before that point
      # gets reset rather than sitting there forever. The default is 10 minutes,
      # which in practice means holding the power button long before it fires.
      # Three minutes is still well clear of a slow-but-working shutdown while
      # short enough to be worth waiting out.
      systemd.settings.Manager.RebootWatchdogSec = "3min";

      networking.hostName = "tarsonis";

      # Use NetworkManager for WiFi and Ethernet.
      networking.networkmanager.enable = true;

      # The Plasma *desktop* is gone from this host; Hyprland and niri are the
      # sessions (see modules/features). The login manager is a separate module and
      # stays, because modules/features/luks-auto-login hangs off its
      # `plasmalogin-autologin` PAM stack: greetd would autologin without ever
      # running pam_authenticate, so pam_systemd_loadkey and pam_gnome_keyring —
      # both auth-phase modules — would never fire and the keyring would stay
      # locked.
      services.displayManager.plasma-login-manager.enable = true;

      # Hyprland rather than niri, for its colour management on the P3
      # externals (see modules/features/hyprland). Autologin lands here too.
      services.displayManager.defaultSession = "hyprland";

      # Log straight in after the LUKS passphrase; see the luksAutoLogin module.
      services.displayManager.autoLogin = {
        enable = true;
        user = "mikl";
      };

      # Enable CUPS to print documents.
      services.printing.enable = true;

      hardware.bluetooth = {
        enable = true;
        powerOnBoot = true;
      };

      services.fprintd.enable = true;

      # Enable sound with pipewire.
      services.pulseaudio.enable = false;
      security.rtkit.enable = true;
      services.pipewire = {
        enable = true;
        alsa.enable = true;
        alsa.support32Bit = true;
        pulse.enable = true;
      };

      # Define a user account. Don't forget to set a password with ‘passwd’.
      users.users.mikl = {
        isNormalUser = true;
        description = "Mikkel T. Høgh";
        extraGroups = [
          "docker"
          "networkmanager"
          "wheel"
        ];
        shell = pkgs.fish;
      };

      home-manager.users.mikl = self.homeModules.tarsonis;
      home-manager.backupCommand = "${pkgs.trash-cli}/bin/trash";

      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;

      # List packages installed in system profile. To search, run:
      # $ nix search wget
      environment.systemPackages = with pkgs; [
        # nixpkgs' cargo hook now sets LIBGIT2_NO_VENDOR=1, but the package
        # doesn't list libgit2, so libgit2-sys fails to build. Drop the
        # override once nixpkgs adds it.
        (framework-tool-tui.overrideAttrs (old: {
          buildInputs = old.buildInputs ++ [ libgit2 ];
        }))
      ];

      programs.fish.enable = true;

      programs.nh.flake = "/home/mikl/Projects/Nix/nixen-bixen#tarsonis"; # sets NH_OS_FLAKE variable for you

      # Enable Avahi for use with ldddns.
      services.avahi = {
        enable = true;
        nssmdns4 = true; # plugs avahi into NSS for .local lookups.
        # ldddns needs user services published.
        settings.publish = {
          disable-publishing = false;
          disable-user-service-publishing = false;
          publish-addresses = true;
        };
      };

      # Saved WiFi and VPN connections, and the SSH host keys so a reinstall
      # keeps Tarsonis's identity for machines that SSH into it.
      services.restic.backups.mar-sara.paths = [
        "/home"
        "/etc/NetworkManager/system-connections"
      ]
      ++ lib.concatMap (k: [
        k.path
        "${k.path}.pub"
      ]) config.services.openssh.hostKeys;

      services.hardware.bolt.enable = true;
      services.ldddns.enable = true;

      # Framework ships firmware through LVFS, so fwupd earns its place on this
      # host specifically.
      services.fwupd.enable = true;

      # Enable the OpenSSH daemon.
      services.openssh = {
        enable = true;
        settings = {
          #PasswordAuthentication = false;
          #KbdInteractiveAuthentication = false;
          PermitRootLogin = "no";
          #AllowUsers = [ "cwmyUser" ];
        };
      };

      # KDE Partition Manager needs to be installed system wide, since it ships with a service.
      programs.partition-manager.enable = true;

      services.resolved = {
        enable = true;
        # Tell resolved to leave .local alone, avoid overlap with Avahi.
        settings = {
          Resolve = {
            LLMNR = "no";
            MulticastDNS = "no";
          };
        };
      };

      # This value determines the NixOS release from which the default
      # settings for stateful data, like file locations and database versions
      # on your system were taken. It‘s perfectly fine and recommended to leave
      # this value at the release version of the first install of this system.
      # Before changing this value read the documentation for this option
      # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
      system.stateVersion = "25.11"; # Did you read the comment?

      systemd.services.battery-charge-threshold = {
        description = "Set battery charge limit to 77%";
        after = [ "multi-user.target" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${pkgs.bash}/bin/bash -c 'echo 77 > /sys/class/power_supply/BAT1/charge_control_end_threshold'";
        };
      };

      virtualisation.docker = {
        enable = true;
      };
    };
}
