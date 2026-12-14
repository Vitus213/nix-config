{
  lib,
  pkgs,
  myvars,
  wallpapers,
  refind-minimal,
  ...
}:
#############################################################
#
#  Apollo - my main computer, with NixOS + AMD Ryzen 5 5600 + RTX 3070 LHR GPU, for daily use.
#
#############################################################
let
  refindMinimalTheme = refind-minimal;
  refindMinimalFiles = lib.filesystem.listFilesRecursive refindMinimalTheme;
  refindMinimalThemeFiles =
    (builtins.listToAttrs (
      map (path: {
        name = builtins.unsafeDiscardStringContext (
          "themes/rEFInd-minimal/${lib.removePrefix "${refindMinimalTheme}/" (toString path)}"
        );
        value = path;
      }) refindMinimalFiles
    ))
    // {
      "themes/rEFInd-minimal/icons/os_linux.png" = refindMinimalTheme + "/icons/os_nixos.png";
    };
  # NixOS 模块只安装 refind_x64.efi；补上官方 icons/，主题缺的图标会回退到这里
  refindStockIcons = pkgs.refind + "/share/refind/icons";
  refindStockIconFiles = lib.mapAttrs' (
    name: _: lib.nameValuePair "icons/${name}" (refindStockIcons + "/${name}")
  ) (builtins.readDir refindStockIcons);
in
{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    ../_shared/nvidia.nix
    ../../secrets/flclash.nix
    ../../secrets/apollo-sudo.nix

    ../_shared/preservation.nix
    # rEFInd 安装器包装：旧 generation 折进子菜单、追加 Arch 入口、兜底路径
    ./refind.nix
  ];

  modules.desktop.flclash.tun.enable = true;

  # Match Windows' default RTC behavior for dual boot.
  time.hardwareClockInLocalTime = true;

  boot.loader = {
    # 菜单只停 2 秒，默认进 NixOS
    timeout = 2;
    systemd-boot.enable = false;
    refind = {
      enable = true;
      # 主菜单只留 1 个 NixOS 图标，这 5 代里更旧的由 ./refind.nix 折进子菜单
      maxGenerations = 5;
      # 内联 rEFInd-minimal 的 theme.conf，去掉 hideui 里的 label 以显示选中项文字
      extraConfig = ''
        hideui singleuser,hints,arrows,badges
        icons_dir themes/rEFInd-minimal/icons
        banner themes/rEFInd-minimal/background.png
        banner_scale fillscreen
        selection_big themes/rEFInd-minimal/selection_big.png
        selection_small themes/rEFInd-minimal/selection_small.png
        showtools shutdown
        scanfor manual

        # Keep Windows as the only manual entry before the generated NixOS entries,
        # so the NixOS icon stays second and Arch (appended by ./refind.nix) comes last.
        menuentry "Windows" {
          icon /EFI/refind/themes/rEFInd-minimal/icons/os_win.png
          volume 8de23719-2dee-4179-a6c4-033a2f39df32
          loader /EFI/Microsoft/Boot/bootmgfw.efi
        }
      '';
      additionalFiles = refindStockIconFiles // refindMinimalThemeFiles;
    };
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
