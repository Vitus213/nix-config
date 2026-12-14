{
  lib,
  pkgs,
  ...
}:
{
  home.packages =
    (with pkgs; [
      # GUI apps
      # e-book viewer(.epub/.mobi/...)
      # do not support .pdf
      foliate

      # remote desktop(rdp connect)
      remmina

      # Android CLI/GUI debug tools (adb/fastboot)
      android-tools

      # Orca：多 agent 编排桌面应用（AppImage 封装），Antigravity 额度经其聊天界面驱动官方 agy。
      stably-orca

      # my custom hardened packages
      nixpaks.telegram-desktop
      wechat
      # Keep Feishu on XWayland, but route screen sharing through portal/PipeWire.
      (feishu.override {
        commandLineArgs = "--enable-features=WebRTCPipeWireCapturer";
      })
    ])
    ++ lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [
      pkgs.obsidian
    ];

  # allow fontconfig to discover fonts and configurations installed through home.packages
  # Install fonts at system-level, not user-level
  fonts.fontconfig.enable = false;
}
