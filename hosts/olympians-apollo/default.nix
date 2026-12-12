{
  lib,
  pkgs,
  myvars,
  wallpapers,
  ...
}:
#############################################################
#
#  Apollo - my main computer, with NixOS + AMD Ryzen 5 5600 + RTX 3070 LHR GPU, for daily use.
#
#############################################################
let
  hostName = "apollo"; # Define your hostname.
in
{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    ../_shared/nvidia.nix
    ../../secrets/flclash.nix
    ../../secrets/apollo-sudo.nix

    ../_shared/preservation.nix
    # rEFInd 引导链：主题、旧 generation 子菜单、兜底路径；Arch 入口在下方 extraEntries
    ../_shared/refind.nix
    # 家庭局域网的流量不绕行 Tailscale 子网路由（J1900 宣告 192.168.100.0/24）
    ../_shared/lan-bypass-tailscale.nix
  ];

  modules.desktop.flclash.tun.enable = true;

  # 固定到 LTS 系列：非 LTS 内核 EOL 后会被 nixpkgs 直接删除，导致求值失败
  boot.kernelPackages = pkgs.linuxPackages_6_18;
  # Match Windows' default RTC behavior for dual boot.
  time.hardwareClockInLocalTime = true;

  boot.loader = {
    # 菜单只停 2 秒，默认进 NixOS
    timeout = 2;
    refind = {
      # 主菜单只留 1 个 NixOS 图标，更旧的 generation 由 ../_shared/refind.nix 折进子菜单
      maxGenerations = 5;
      # Windows 是排在生成项之前的唯一手工 stanza，NixOS 图标因此保持在第二位；
      # Arch 由 ../_shared/refind.nix 追加在最后
      extraConfig = ''
        menuentry "Windows" {
          icon /EFI/refind/themes/rEFInd-minimal/icons/os_win.png
          volume 8de23719-2dee-4179-a6c4-033a2f39df32
          loader /EFI/Microsoft/Boot/bootmgfw.efi
        }
      '';
    };
    efi = {
      canTouchEfiVariables = true;
      efiSysMountPoint = "/boot";
    };
  };

  # 梵想盘 ESP（/dev/nvme0n1p1）的 PARTUUID；Arch 的 GRUB 装在 \EFI\arch\grubx64.efi。
  modules.boot.refind.extraEntries = ''
    menuentry "Arch (Fanxiang)" {
      icon /EFI/refind/themes/rEFInd-minimal/icons/os_arch.png
      volume d622b8d9-1955-4025-b242-c9147a7fa67d
      loader /EFI/arch/grubx64.efi
    }
  '';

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

  networking = {
    inherit hostName;

    networkmanager.enable = true; # provides nmcli/nmtui for wifi adjustment
    useDHCP = lib.mkDefault true;
  };

  networking.useNetworkd = false;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.11"; # Did you read the comment?
}
