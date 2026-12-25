{
  config,
  lib,
  pkgs,
  ...
}:
let
  # 关闭 hindsight.autoRetain 后的夜间写入通道：为有新增轮次的会话各启动一个无头 omp，
  # 由提示词提炼最终结论并 retain。用法与状态文件见 documents/hindsight.md。
  stateDir = "${config.xdg.stateHome}/omp-memory-distill";
  distill = pkgs.writeShellScriptBin "omp-memory-distill" ''
    exec ${pkgs.python3}/bin/python3 -I -X utf8 ${./omp_memory_distill.py} \
      --prompt ${./distill.md} \
      --schema ${./result-schema.json} \
      --state-dir ${stateDir} \
      --model magpie/auto/glm-5.4:high "$@"
  '';
in
{
  home.packages = [ distill ];

  systemd.user.services.omp-memory-distill = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    Unit.Description = "Distil new omp session turns into Hindsight memory";
    Service = {
      Type = "oneshot";
      ExecStart = lib.getExe distill;
    };
  };

  # 23:50 起随机延迟 10 分钟内运行；错过的触发在下次开机补跑。
  systemd.user.timers.omp-memory-distill = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    Unit.Description = "Nightly omp memory distillation";
    Timer = {
      OnCalendar = "*-*-* 23:50:00";
      RandomizedDelaySec = "10m";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };

  # macOS 由 launchd 在 23:50 触发，随机延迟用 shell 实现；睡眠中错过的触发在唤醒时补跑。
  launchd.agents.omp-memory-distill = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = true;
    config = {
      ProgramArguments = [
        "${pkgs.bash}/bin/bash"
        "-c"
        "sleep $((RANDOM % 600)); exec ${lib.getExe distill}"
      ];
      StartCalendarInterval = [
        {
          Hour = 23;
          Minute = 50;
        }
      ];
      # launchd 的 PATH 只有系统目录；macOS 上 omp 是 bun 全局垫片，bun 装在 Home Manager 的 profile 里。
      EnvironmentVariables.PATH = lib.concatStringsSep ":" [
        "${config.home.profileDirectory}/bin"
        "${config.home.homeDirectory}/.cache/.bun/bin"
        "/usr/bin"
        "/bin"
        "/usr/sbin"
        "/sbin"
      ];
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/omp-memory-distill.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/omp-memory-distill.log";
    };
  };
}
