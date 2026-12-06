{ ... }:
{
  ###################################################################################
  #
  #  Core configuration for nix-darwin
  #
  #  All the configuration options are documented here:
  #    https://daiderd.com/nix-darwin/manual/index.html#sec-options
  #
  # History Issues:
  #  1. Fixed by replace the determined nix-installer by the official one:
  #     https://github.com/LnL7/nix-darwin/issues/149#issuecomment-1741720259
  #
  ###################################################################################

  # Nix is managed by the externally installed daemon (currently Lix on artemis).
  nix.enable = false;

  # 外部 Nix daemon 接管安装（nix.enable = false），nix-darwin 的
  # nix.gc 模块不可用。用户级任务每周日 03:00 清理用户 profile 中
  # 7 天前的旧代际，再回收不可达路径。
  launchd.user.agents."nix-gc" = {
    serviceConfig = {
      ProgramArguments = [
        "/nix/var/nix/profiles/default/bin/nix-collect-garbage"
        "--delete-older-than"
        "7d"
      ];
      StartCalendarInterval = [
        {
          Hour = 3;
          Minute = 0;
          Weekday = 0;
        }
      ];
    };
  };

  # system profile 归 root，用户任务无法删除其旧代际。
  # 每周保留最近 3 个系统代际，清掉 7 天前的构建临时目录，再回收不可达路径。
  launchd.daemons."nix-gc-system" = {
    serviceConfig = {
      ProgramArguments = [
        "/bin/sh"
        "-c"
        ''
          bin=/nix/var/nix/profiles/default/bin
          # daemon 被中断时留下的构建目录不属于任何闭包，GC 不会回收它们。
          /usr/bin/find /nix/var/nix/builds -mindepth 1 -maxdepth 1 -type d -mtime +7 -exec /bin/rm -rf {} +
          "$bin/nix-env" -p /nix/var/nix/profiles/system --delete-generations +3 &&
            exec "$bin/nix-collect-garbage"
        ''
      ];
      EnvironmentVariables.NIX_REMOTE = "daemon";
      StartCalendarInterval = [
        {
          Hour = 3;
          Minute = 30;
          Weekday = 0;
        }
      ];
      StandardOutPath = "/Library/Logs/org.nixos.nix-gc-system.stdout.log";
      StandardErrorPath = "/Library/Logs/org.nixos.nix-gc-system.stderr.log";
    };
  };

  system.stateVersion = 5;

}
