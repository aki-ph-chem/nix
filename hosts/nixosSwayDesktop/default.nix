{
  inputs,
}:

let
  inherit (inputs)
    nixpkgs
    nixpkgs-gtk2
    home-manager
    self
    dotfiles
    pgopher
    containerd-shim-wasmtime-v1
    ;
  system = "x86_64-linux";
  pkgs = import nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };
  # nixpkgs used only to provide gtk2 for PGOPHER (docs/gtk2-pgopher.md)
  pkgsGtk2 = nixpkgs-gtk2.legacyPackages.${system};
  userName = "aki";
  # flakeRoot is path which flake.nix exists
  flakeRoot = self.outPath;
  swayConfigBase = builtins.readFile "${dotfiles}/sway/config";
  shellConfigs = {
    envVarShell = "";
    aliases = {
      lock = ''
        swaylock \
        	--screenshots \
        	--clock \
        	--indicator \
        	--indicator-radius 100 \
        	--indicator-thickness 7 \
        	--effect-blur 7x5 \
        	--effect-vignette 0.5:0.5 \
        	--ring-color bb00cc \
        	--key-hl-color 880033 \
        	--line-color 00000000 \
        	--inside-color 00000088 \
        	--separator-color 00000000 \
        	--grace 2 \
        	--fade-in 1'';
    };
  };
in
nixpkgs.lib.nixosSystem {
  inherit pkgs;

  modules = [
    {
      imports = [
        (import "${flakeRoot}/nixos/fonts" { inherit pkgs; })
        (import "${flakeRoot}/nixos/sway" { inherit pkgs userName; })
        (import "${flakeRoot}/nixos/sound" { inherit pkgs userName; })
        (import "${flakeRoot}/nixos/gpg" { inherit pkgs userName; })
        (import "${flakeRoot}/nixos/polkit" { inherit pkgs; })
        (import "${flakeRoot}/nixos/gui-app" { inherit pkgs pkgsGtk2 pgopher userName; })
        (import "${flakeRoot}/nixos/nix-ld" { inherit pkgs; })
        (import "${flakeRoot}/nixos/locale" { inherit pkgs; })
        (import "${flakeRoot}/nixos/virtualisation" {
          inherit pkgs containerd-shim-wasmtime-v1;
          isAutoStart = true;
        })
        (import "${flakeRoot}/nixos/cockpit" { inherit pkgs; })
        (import "${flakeRoot}/nixos/nvidia" { inherit pkgs; })
        # Include the results of the hardware scan.
        ./hardware-configuration.nix
        home-manager.nixosModules.home-manager
        {
          home-manager.useUserPackages = true;
          home-manager.users."${userName}" = {
            home.stateVersion = "26.05";
            imports = [
              "${flakeRoot}/modules/neovim.nix"
              "${flakeRoot}/modules/cli-tools.nix"
              "${flakeRoot}/modules/git.nix"
              "${flakeRoot}/modules/i18n.nix"
              "${flakeRoot}/modules/nerd-fonts.nix"
              (import "${flakeRoot}/modules/shell.nix" { inherit pkgs shellConfigs; })
              (import "${flakeRoot}/modules/wezterm.nix" { inherit dotfiles; })
              "${flakeRoot}/modules/zellij.nix"
              "${flakeRoot}/modules/opencode.nix"
              "${flakeRoot}/modules/deepseek-harness.nix"
              (import "${flakeRoot}/modules/agent-skills.nix" { inherit inputs pkgs; })
            ];
            home.packages = [
            ];

            home.file = {
              # sway
              ".config/sway/config" = {
                text = ''
                  ${swayConfigBase}

                  # screen shot by flamegraph
                  bindsym Print exec flameshot gui -p $HOME/Pictures/ScreenShot/
                '';
              };
              # waybar
              ".config/waybar" = {
                source = "${dotfiles}/sway/waybar";
                recursive = true;
              };
              # rofi
              ".config/rofi" = {
                source = "${dotfiles}/rofi";
                recursive = true;
              };
              # wlogout
              ".config/wlogout" = {
                source = "${dotfiles}/wlogout";
                recursive = true;
              };
            };
          };
        }
      ];

      # Use the systemd-boot EFI boot loader.
      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;
      boot.kernelPackages = pkgs.linuxPackages_latest; # Use latest kernel.
      boot.kernelParams = [ "pcie_aspm=off" ]; # Fix r8169 NIC link instability

      # Disable EEE (Energy Efficient Ethernet) for RTL8125B stability
      systemd.services.disable-eee = {
        description = "Disable EEE on enp3s0";
        wantedBy = [ "network-online.target" ];
        after = [ "network-online.target" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.ethtool}/bin/ethtool --set-eee enp3s0 eee off tx off";
          RemainAfterExit = true;
        };
      };

      networking.hostName = "nixos"; # Define your hostname.
      # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.
      networking.networkmanager.enable = true; # Easiest to use and most distros use this by default.

      # Set your time zone.
      time.timeZone = "Asia/Tokyo";

      console = {
        font = "Lat2-Terminus16";
        keyMap = "us";
        useXkbConfig = false; # use xkb.options in tty.
      };

      environment.systemPackages = with pkgs; [
        vim
        wget
        fastfetch
        tree
        htop
      ];

      # Enable touchpad support (enabled default in most desktopManager).
      # services.libinput.enable = true;

      # Define a user account. Don't forget to set a password with ‘passwd’.
      users.users."${userName}" = {
        isNormalUser = true;
        extraGroups = [
          "wheel"
          "networkmanager"
          "docker"
          "libvirtd"
        ]; # Enable ‘sudo’ for the user.
        packages = with pkgs; [
        ];
      };
      # uninstall nano
      programs.nano.enable = false;

      # OpenSSH
      # Enable the OpenSSH daemon.
      services.openssh = {
        enable = true;
        settings = {
          UseDns = false;
          LogLevel = "VERBOSE";
          ClientAliveInterval = 60;
          ClientAliveCountMax = 3;
          TcpKeepAlive = true;
        };
      };

      environment.sessionVariables = {
        EDITOR = "nvim";
      };

      # make flakes and nix-command active
      nix = {
        settings = {
          auto-optimise-store = true;
          experimental-features = [
            "nix-command"
            "flakes"
          ];
        };
      };

      # flatpak
      # flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
      services.flatpak.enable = true;
      xdg.portal.enable = true;

      system.stateVersion = "25.05"; # Did you read the comment?
    }
  ];
}
