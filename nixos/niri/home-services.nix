{ config, lib, pkgs, ... }:
let
  # Keep this invocation aligned with nixos/sway/home-services.nix. Niri used
  # to launch swayidle from its config with the same screen lock command.
  swaylockCommand = lib.concatStringsSep " " [
    "${pkgs.swaylock-effects}/bin/swaylock"
    "--screenshots"
    "--clock"
    "--indicator"
    "--indicator-radius 100"
    "--indicator-thickness 7"
    "--effect-blur 7x5"
    "--effect-vignette 0.5:0.5"
    "--ring-color bb00cc"
    "--key-hl-color 880033"
    "--line-color 00000000"
    "--inside-color 00000088"
    "--separator-color 00000000"
    "--grace 2"
    "--fade-in 1"
  ];

  niriService = "niri.service";

  # niri-session starts niri.service and stops graphical-session.target after
  # it exits. Start units with niri.service, but also stop them with
  # graphical-session.target so cleanup still works after a compositor crash,
  # when niri.service has already failed before the shutdown target runs.
  niriSessionService = { unit ? { }, service }:
    {
      Unit = {
        PartOf = [ niriService "graphical-session.target" ];
        After = [ niriService "graphical-session.target" ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      } // unit;
      Service = service;
      Install.WantedBy = [ niriService ];
    };
in
{
  systemd.user.services.waybar-niri = niriSessionService {
    unit = {
      Description = "Waybar for Niri";
      Documentation = "https://github.com/Alexays/Waybar/wiki";
      StartLimitIntervalSec = "0";
    };
    service = {
      ExecStart = lib.escapeShellArgs [
        "${pkgs.waybar}/bin/waybar"
        "--config"
        "${config.xdg.configHome}/niri/waybar/config"
        "--style"
        "${config.xdg.configHome}/niri/waybar/style.css"
      ];
      ExecReload = "${pkgs.coreutils}/bin/kill -SIGUSR2 $MAINPID";
      KillMode = "mixed";
      Restart = "always";
      RestartSec = "2s";
    };
  };

  systemd.user.services.swayidle-niri = niriSessionService {
    unit = {
      Description = "Idle manager for Niri";
      Documentation = "man:swayidle(1)";
    };
    service = {
      Type = "simple";
      # Keep spawned commands alive when swayidle restarts, e.g. activation.
      KillMode = "process";
      # swayidle executes commands using "sh -c", so the PATH needs a shell.
      Environment = [ "PATH=${lib.makeBinPath [ pkgs.bash ]}" ];
      ExecStart = "${pkgs.swayidle}/bin/swayidle -w before-sleep ${
        lib.escapeShellArg swaylockCommand
      }";
      Restart = "always";
    };
  };

  systemd.user.services.clipman-niri = niriSessionService {
    unit.Description = "Clipboard management daemon for Niri";
    service = {
      ExecStart =
        "${pkgs.wl-clipboard}/bin/wl-paste -t text --watch ${pkgs.clipman}/bin/clipman store --no-persist";
      ExecReload = "${pkgs.coreutils}/bin/kill -SIGUSR2 $MAINPID";
      Restart = "on-failure";
      KillMode = "mixed";
    };
  };

  systemd.user.services.fcitx5-niri = niriSessionService {
    unit.Description = "Fcitx5 input method editor for Niri";
    service = {
      # Use the package built by Home Manager with the configured addons.
      ExecStart = "${config.i18n.inputMethod.package}/bin/fcitx5";
      Restart = "on-failure";
      RestartSec = "2s";
    };
  };

  systemd.user.services.kanshi-niri = niriSessionService {
    unit = {
      Description = "Dynamic output configuration for Niri";
      Documentation = "man:kanshi(1)";
    };
    service = {
      Type = "simple";
      ExecStart = "${pkgs.kanshi}/bin/kanshi";
      ExecReload = "${lib.getExe' pkgs.kanshi "kanshictl"} reload";
      Restart = "always";
    };
  };
}
