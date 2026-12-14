{
  imports = [ ./hardware-configuration.nix ];

  boot.loader.systemd-boot.enable = true;
  zramSwap.enable = false;

  services.sunshine.enable = true;
  services.tuned.ppdSettings.main.default = "performance";

  # 通用桌面模板保持开机直接进入 niri。
  modules.desktop.autoLogin.enable = true;
  system.stateVersion = "25.11";
}
