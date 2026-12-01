{
  # 显式由桌面 output 组合；这里是两组模块列表，不是 scanPaths 自动导入的 NixOS 模块。
  nixos-modules = [
    ../../modules/nixos/desktop.nix
    ../../hardening/nixpaks
    {
      modules.desktop.fonts.enable = true;
      modules.desktop.wayland.enable = true;
      programs.niri.enable = true;
    }
  ];

  home-modules = [
    ../../home/linux/gui.nix
    { modules.desktop.niri.enable = true; }
  ];
}
