{ config, lib, pkgs, ... }:
{
  # libinput-gestures reads the same configuration file as before, while
  # systemd owns its lifecycle and exposes failures in the user journal.
  systemd.user.services.libinput-gestures = {
    Unit = {
      Description = "Touchpad gestures for Sway";
      PartOf = [ "sway-session.target" ];
      After = [ "sway-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.libinput-gestures}/bin/libinput-gestures";
      Restart = "on-failure";
      RestartSec = "2s";
      Environment = [
        "PATH=${
          lib.makeBinPath [
            pkgs.sway
            pkgs.coreutils
          ]
        }:${config.home.profileDirectory}/bin"
      ];
    };
    Install.WantedBy = [ "sway-session.target" ];
  };
}
