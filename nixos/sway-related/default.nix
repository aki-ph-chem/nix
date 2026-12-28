{ pkgs, userName }:
{
  services.libinput.enable = true;

  users.users."${userName}".packages = with pkgs; [
    ## sway-related
    swaylock-effects
    wlogout
    # nixpkgs labels the 2026-01-13 source as 2.8, but it still reports 2.7;
    # use the real version so pythonMetadataCheckPhase passes.
    (waypaper.overridePythonAttrs (_: { version = "2.7"; }))
    flameshot
    libinput-gestures
  ];
}
