{
  lib,
  config,
  pkgs,
  ...
}:
let
  # Bun 全局安装的入口（`bun add -g voiceless`），之后用 `voiceless update` 升级，
  # 不经过 nix-config。daemon 与浮层只依赖这个稳定路径。
  voicelessBin = "${config.home.homeDirectory}/.cache/.bun/bin/voiceless";
in
{
  home.packages = with pkgs; [
    # 剪贴板兜底注入：把文本镜像到 X11 剪贴板，供微信等 XWayland 应用粘贴
    xsel
    xdotool
    wtype
    wl-clipboard
  ];

  # 常驻 daemon：模型常驻、快捷键只发一条 D-Bus 指令，并在
  # http://127.0.0.1:8790/ 提供网页控制台。需要 Wayland 会话做注入；
  # 识别配置在 ~/.config/voiceless/config.toml（含密钥，不由 Nix 管理）。
  systemd.user.services.voiceless = {
    Unit = {
      Description = "Voiceless headless 语音输入 daemon";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${voicelessBin} daemon --mode quick";
      Restart = "on-failure";
      RestartSec = 2;
      TimeoutStopSec = 20;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # 浮层文件（eww.yuck、样式、事件脚本）是 voiceless 仓库 contrib/eww-overlay 的副本，
  # 发到 ~/.config/eww-voiceless；daemon 的 ctl watch 事件格式变化时同步更新。
  home.file.".config/eww-voiceless" = {
    source = ./overlay;
    recursive = true;
  };

  # 专用于浮层的 eww daemon（独立 --config 目录，不影响用户自己的 eww）。
  systemd.user.services.voiceless-overlay-eww = {
    Unit = {
      Description = "eww daemon for the Voiceless overlay";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${lib.getExe pkgs.eww} --config %h/.config/eww-voiceless daemon --no-daemonize";
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # 订阅 daemon 事件并驱动 pill。graphical-session.target 必须列在 After 里：
  # target 会给它 Wants 的每个单元加 After，否则经 voiceless.service 成环，
  # 登录时该 job 会被 systemd 丢掉。
  systemd.user.services.voiceless-overlay = {
    Unit = {
      Description = "Voiceless overlay event watcher";
      After = [
        "graphical-session.target"
        "voiceless.service"
        "voiceless-overlay-eww.service"
      ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${lib.getExe pkgs.python3} %h/.config/eww-voiceless/voiceless-overlay.py";
      Environment = [
        "VOICELESS_BIN=${voicelessBin}"
        "EWW_BIN=${lib.getExe pkgs.eww}"
        "EWW_CONFIG=%h/.config/eww-voiceless"
      ];
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
