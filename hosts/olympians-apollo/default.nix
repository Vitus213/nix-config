{
  myvars,
  wallpapers,
  ...
}:
#############################################################
#
#  Apollo - my main computer, with NixOS + AMD Ryzen 5 5600 + RTX 3070 LHR GPU, for daily use.
#
#############################################################
{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    ../_shared/nvidia.nix
    ../_shared/agy.nix
    ../../secrets/flclash.nix
    ../../secrets/apollo-sudo.nix

    ../_shared/preservation.nix
    ../_shared/limine.nix
    # 家庭局域网的流量不绕行 Tailscale 子网路由（J1900 宣告 192.168.100.0/24）
    ../_shared/lan-bypass-tailscale.nix
  ];

  modules.desktop.flclash.tun.enable = true;

  # Match Windows' default RTC behavior for dual boot.
  time.hardwareClockInLocalTime = true;

  boot.loader.limine = {
    maxGenerations = 5;
    # 两块 NVMe 的枚举顺序会变，按各自 ESP 的 GPT 分区 GUID 查找。
    extraEntries = ''
      /Windows
          protocol: efi
          path: guid(8de23719-2dee-4179-a6c4-033a2f39df32):/EFI/Microsoft/Boot/bootmgfw.efi

      /Arch (Fanxiang)
          protocol: efi
          path: guid(d622b8d9-1955-4025-b242-c9147a7fa67d):/EFI/arch/grubx64.efi
    '';
  };

  # Zram consumes physical memory for compression, which can cause a deadlock and system hang if the model size approaches the physical memory limit.
  zramSwap.enable = false;

  # BoxLite managed volumes and rootless bind mounts use FUSE allow_other.
  programs.fuse.userAllowOther = true;

  services.sunshine.enable = true;
  services.tuned.ppdSettings.main.default = "performance";

  # 开机先认证并解锁钥匙环，再启动 niri 与自启动应用。
  services.displayManager.noctalia-greeter = {
    enable = true;
    settings = {
      user.default = myvars.username;
      session.default = "niri";
      appearance.wallpaper = {
        path = "${wallpapers}/jpg/dome.jpg";
        fill_mode = "crop";
      };
      clock = {
        enabled = true;
        position = "above-panel";
        time_format = "{:%H:%M}";
      };
      output.scale = 1.24;
      auth.allow_empty_password = false;
    };
  };

  system.stateVersion = "25.11";
}
