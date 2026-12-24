{ pkgs, ... }: {
  services.cockpit = {
    enable = true;
    port = 9090;
    allowed-origins = [ "http://localhost:9090" ];
  };
  security.pam.services.cockpit.enable = true;
}
