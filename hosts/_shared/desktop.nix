{
  # 显式由桌面 output 组合；这里是两组模块列表，不是 scanPaths 自动导入的 NixOS 模块。
  nixos-modules = [
    ../../modules/nixos/desktop.nix
    ../../hardening/nixpaks
    (
      { lib, pkgs, ... }:
      {
        # 固定到 LTS，避免非 LTS 内核 EOL 后从 nixpkgs 移除。
        boot.kernelPackages = pkgs.linuxPackages_6_18;
        networking = {
          networkmanager.enable = true;
          useDHCP = lib.mkDefault true;
          useNetworkd = false;
        };
        modules.desktop.fonts.enable = true;
        modules.desktop.wayland.enable = true;
        programs.niri.enable = true;
      }
    )
  ];

  home-modules = [
    ../../home/linux/gui.nix
    { modules.desktop.niri.enable = true; }
  ];
}
