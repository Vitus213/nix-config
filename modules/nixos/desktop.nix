{
  pkgs,
  config,
  lib,
  myvars,
  ...
}:
with lib;
let
  cfgWayland = config.modules.desktop.wayland;
  cfgAutoLogin = config.modules.desktop.autoLogin;
in
{
  imports = [
    ./base
    ../base
    ./desktop
  ];

  options.modules.desktop = {
    wayland = {
      enable = mkEnableOption "Wayland Display Server";
    };
    autoLogin = {
      # 自动登录不经过 PAM 认证，登录 keyring 没有密码可解锁；仅无显示器主机需要。
      enable = mkEnableOption "greetd auto-login via initial_session";
    };
  };

  config = mkMerge [
    (mkIf cfgWayland.enable {
      ####################################################################
      #  NixOS's Configuration for Wayland based Window Manager
      ####################################################################
      services = {
        xserver.enable = false; # disable xorg server
        # https://wiki.archlinux.org/title/Greetd
        greetd = {
          enable = true;
          settings = {
            # tuigreet 以独立 greeter 用户运行：若与登录用户同 uid，greeter 会话会先为该用户
            # 起一个无密码的 gnome-keyring 守护进程，登录时解锁的是它，随后它随 greeter 会话退出。
            default_session = {
              user = "greeter";
              command = mkIf (!config.services.displayManager.noctalia-greeter.enable) (
                "${pkgs.tuigreet}/bin/tuigreet --time --cmd '$HOME/.wayland-session'"
              );
            };
          }
          // (optionalAttrs cfgAutoLogin.enable {
            initial_session = {
              user = myvars.username;
              command = "$HOME/.wayland-session";
            };
          });
        };
      };
    })
  ];
}
