{ pkgs, ... }: {
  # Sway runs kanshi from nixos/sway/home-services.nix. This unit remains for
  # Niri, whose sessions are still started outside systemd.
  systemd.user.services.kanshi-niri = {
    description = "kanshi daemon for Niri";
    environment = {
      WAYLAND_DISPLAY = "wayland-1";
      DISPLAY = ":0";
    };

    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.kanshi}/bin/kanshi";
    };

    # Install
    wantedBy = [ "niri-session.target" ];
  };
}
