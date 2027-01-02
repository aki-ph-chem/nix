{ lib, pkgs, ... }:
let
  swaySessionTarget = "sway-session.target";

  # Waybar's package unit uses the session-global target and does not retry
  # exits. Keep the Home Manager unit, but make this Sway session its only
  # owner and restart it for as long as that session is active.
  waybarService = {
    Unit = {
      PartOf = lib.mkForce [ swaySessionTarget ];
      StartLimitIntervalSec = "0";
    };
    Service = {
      Restart = lib.mkForce "always";
      RestartSec = "2s";
    };
    Install.WantedBy = lib.mkForce [ swaySessionTarget ];
  };

  # A failed subscribe means Sway is gone too, so stop the target on any
  # return from swaymsg rather than waiting for a graceful shutdown.
  swaySessionWatch = pkgs.writeShellScript "sway-session-watch" ''
    ${pkgs.sway}/bin/swaymsg -t subscribe '["shutdown"]' >/dev/null 2>&1
    ${pkgs.systemd}/bin/systemctl --user stop --no-block ${swaySessionTarget}
  '';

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
in
{
  home.packages = with pkgs; [
    flameshot
    libinput-gestures
    swaylock-effects
    wlogout
    # nixpkgs labels the 2026-01-13 source as 2.8, but it still reports 2.7;
    # use the real version so pythonMetadataCheckPhase passes.
    (waypaper.overridePythonAttrs (_: { version = "2.7"; }))
  ];

  # These services belong to Sway, not to every Wayland session. Binding them
  # to graphical-session.target lets Niri start them as well, and a Sway stop
  # does not stop that target.
  programs.waybar = {
    enable = true;
    systemd = {
      enable = true;
      targets = [ swaySessionTarget ];
    };
  };

  systemd.user.services.waybar = waybarService;

  i18n.inputMethod.fcitx5.systemd.enable = true;
  systemd.user.services.fcitx5-daemon = {
    Unit = {
      PartOf = lib.mkForce [ swaySessionTarget ];
      After = lib.mkForce [ swaySessionTarget ];
    };
    Service = {
      Restart = "on-failure";
      RestartSec = "2s";
    };
    Install.WantedBy = lib.mkForce [ swaySessionTarget ];
  };

  # Sway does not run XDG autostart, but Niri does and also runs its own
  # fcitx5 service. Hide Fcitx's entry so neither session starts a second
  # daemon through XDG autostart.
  xdg.configFile."autostart/org.fcitx.Fcitx5.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Fcitx 5
    Hidden=true
  '';

  services.swayidle = {
    enable = true;
    systemdTargets = [ swaySessionTarget ];
    events.before-sleep = swaylockCommand;
  };

  services.clipman = {
    enable = true;
    systemdTarget = swaySessionTarget;
    extraArgs = [ "--no-persist" ];
  };

  services.kanshi = {
    # Keep the shared dotfile configuration at ~/.config/kanshi/config.
    enable = true;
    systemdTarget = swaySessionTarget;
  };

  # programs.sway stops its target only after a graceful shutdown. This unit
  # also stops it when the compositor socket disappears on a crash.
  systemd.user.services.sway-session-watch = {
    Unit = {
      Description = "Stop Sway services when the compositor exits";
      PartOf = [ swaySessionTarget ];
      After = [ swaySessionTarget ];
    };
    Service = {
      Type = "simple";
      ExecStart = swaySessionWatch;
    };
    Install.WantedBy = [ swaySessionTarget ];
  };
}
