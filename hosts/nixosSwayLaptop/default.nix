{
  inputs,
}:

let
  inherit (inputs)
    nixpkgs
    nixpkgs-gtk2
    lanzaboote
    home-manager
    self
    pgopher
    containerd-shim-wasmtime-v1
    ;
  stdenv.hostPlatform.system = "x86_64-linux";
  pkgs = nixpkgs.legacyPackages.${stdenv.hostPlatform.system};
  # nixpkgs used only to provide gtk2 for PGOPHER (docs/gtk2-pgopher.md)
  pkgsGtk2 = nixpkgs-gtk2.legacyPackages.${stdenv.hostPlatform.system};
  userName = "aki";
  # flakeRoot is path which flake.nix exists
  flakeRoot = self.outPath;
  dotfiles = flakeRoot + "/dotfiles";
  swayConfigBase = builtins.readFile "${dotfiles}/sway/config";
  # configs for shell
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
    lanzaboote.nixosModules.lanzaboote
    (
      { pkgs, lib, ... }:
      {
        boot.loader.systemd-boot.enable = lib.mkForce false;

        boot.lanzaboote = {
          enable = true;
          pkiBundle = "/var/lib/sbctl";
          # see https://github.com/nix-community/lanzaboote/blob/master/nix/modules/lanzaboote.nix
          configurationLimit = 7;
        };
      }
    )
    {
      imports = [
        (import "${flakeRoot}/nixos/fonts" { inherit pkgs; })
        (import "${flakeRoot}/nixos/sway" { inherit pkgs userName; })
        "${flakeRoot}/nixos/kanshi"
        "${flakeRoot}/nixos/niri"
        (import "${flakeRoot}/nixos/sway-related" { inherit pkgs userName; })
        (import "${flakeRoot}/nixos/sound" { inherit pkgs userName; })
        (import "${flakeRoot}/nixos/gpg" { inherit pkgs userName; })
        (import "${flakeRoot}/nixos/polkit" { inherit pkgs; })
        (import "${flakeRoot}/nixos/gui-app" { inherit pkgs pkgsGtk2 pgopher userName; })
        (import "${flakeRoot}/nixos/nix-ld" { inherit pkgs; })
        (import "${flakeRoot}/nixos/locale" { inherit pkgs; })
        (import "${flakeRoot}/nixos/virtualisation" { inherit pkgs containerd-shim-wasmtime-v1; })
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
              "${flakeRoot}/modules/latex.nix"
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

                  # start libinput-gestures
                  exec libinput-gestures

                  exec_always "systemctl --user start sway-session.target"
                '';
              };
              # niri
              ".config/niri" = {
                source = "${dotfiles}/niri";
                recursive = true;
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
              # kanshi
              ".config/kanshi" = {
                source = "${dotfiles}/sway/kanshi";
                recursive = true;
              };
              # wlogout
              ".config/wlogout" = {
                source = "${dotfiles}/wlogout";
                recursive = true;
              };
              # config for libinput-gestures
              # ref: https://github.com/bulletmark/libinput-gestures
              ".config/libinput-gestures.conf" = {
                text = ''
                  gesture swipe left 3  swaymsg workspace next
                  gesture swipe right 3 swaymsg workspace prev
                '';
              };

            };
          };
        }
      ];

      # Use the systemd-boot EFI boot loader.
      boot.loader.efi.canTouchEfiVariables = true;
      boot.kernelPackages = pkgs.linuxPackages_latest; # Use latest kernel.

      # Swap file
      swapDevices = [
        {
          device = "/var/lib/swapfile";
          size = 32 * 1024; # 32 GB
        }
      ];

      networking.hostName = "nix"; # Define your hostname.
      networking.networkmanager.enable = true; # Easiest to use and most distros use this by default.
      # tempolay remove config for iwd
      /*
          networking.networkmanager.wifi.backend = "iwd"; # Enables wireless support via iwd.
          # config for iwd
          networking.wireless.iwd.settings = {
            Network = {
              EnableIPv6 = true;
            };
            Settings = {
              AutoConnect = true;
            };
          };
        **
      */
      # firewall: deny all in-comming
      networking.firewall.enable = true;
      # enable bluetooth
      hardware.bluetooth.enable = true;
      # tailscale
      services.tailscale.enable = true;

      # OpenSSH
      # Enable the OpenSSH daemon.
      services.openssh.enable = true;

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
        # For debugging and troubleshooting Secure Boot.
        sbctl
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
          "containerd"
          "libvirtd"
          "input"
        ]; # Enable ‘sudo’ for the user.
        packages = with pkgs; [
        ];
      };
      # uninstall nano
      programs.nano.enable = false;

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
      services.flatpak.enable = true;
      xdg.portal.enable = true;

      system.stateVersion = "25.05"; # Did you read the comment?
    }
  ];
}
