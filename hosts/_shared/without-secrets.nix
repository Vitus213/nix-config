{ lib, osConfig, ... }:
{
  config = lib.mkIf (!(osConfig.modules.secrets.desktop.enable or false)) {
    modules.ssh.homelab.enable = false;
    home.activation.configureGhAuth = lib.mkForce "";
    xdg.configFile."agenix/github_token".enable = lib.mkForce false;
    xdg.configFile."totp/secrets.conf".enable = lib.mkForce false;
  };
}
