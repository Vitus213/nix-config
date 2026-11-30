{
  lib,
  pkgs,
  ...
}:
#############################################################
#
#  Generic - reusable NixOS desktop host without private secrets or preservation.
#
#############################################################
let
  hostName = "generic"; # Define your hostname.
in
{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    # 可选能力（默认关闭），按需解开注释：
    # ../_shared/nvidia.nix
    # ../_shared/preservation.nix
  ];

  # 固定到 LTS 系列：非 LTS 内核 EOL 后会被 nixpkgs 直接删除，导致求值失败
  boot.kernelPackages = pkgs.linuxPackages_6_18;

  boot.loader = {
    grub.enable = false;
    systemd-boot.enable = true;
    efi = {
      canTouchEfiVariables = true;
      efiSysMountPoint = "/boot";
    };
  };

  # Zram consumes physical memory for compression, which can cause a deadlock and system hang if the model size approaches the physical memory limit.
  zramSwap.enable = false;

  services.sunshine.enable = true;
  services.tuned.ppdSettings.main.default = "performance";

  # generic 不启用 secrets，因此 /etc/agenix/nix-access-tokens 不存在。
  # 必须用 mkForce 覆盖 modules/nixos/base/nix.nix 里的 `!include`，否则启动时 nix 会报错。
  nix.extraOptions = lib.mkForce ''
    builders-use-substitutes = true
  '';

  networking = {
    inherit hostName;

    networkmanager.enable = true; # provides nmcli/nmtui for wifi adjustment
    useDHCP = lib.mkDefault true;
  };

  networking.useNetworkd = false;

  # 通用桌面模板保持开机直接进入 niri；自动登录不经过 PAM 认证，login keyring 需手动解锁
  modules.desktop.autoLogin.enable = true;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.11"; # Did you read the comment?
}
