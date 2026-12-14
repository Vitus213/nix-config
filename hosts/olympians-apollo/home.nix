{
  lib,
  pkgs,
  myvars,
  ...
}:
let
  # j1900 的 Vaultwarden 异地备份：拉取 backup-vaultwarden.service（每日 23:00）产出的
  # /var/backup/vaultwarden，按日期存放，保留 30 天。apollo 的 ~/.ssh/id_ed25519 已授权 j1900 root。
  vaultwardenBackupPull = pkgs.writeShellApplication {
    name = "vaultwarden-backup-pull";
    runtimeInputs = with pkgs; [
      coreutils
      findutils
      openssh
      rsync
    ];
    text = ''
      dest="$HOME/backups/vaultwarden"
      today="$dest/$(date +%F)"
      mkdir -p "$dest"
      chmod 700 "$dest"
      rsync -a --delete -e "ssh -o BatchMode=yes -o ConnectTimeout=15" \
        root@${myvars.networking.hostsAddr.j1900.ipv4}:/var/backup/vaultwarden/ "$today/"
      find "$dest" -mindepth 1 -maxdepth 1 -type d -mtime +30 -exec rm -rf {} +
    '';
  };
in
{
  modules.desktop.nvidia.enable = true;
  modules.desktop.forceX11Compat.enable = true;
  modules.desktop.workApps.enable = true; # Slack、Notion、Linear

  # Tern #481：只隐藏运行中的计时器，保留工具结束后的耗时。
  xdg.configFile."tern/plugins/hide-omp-timers/plugin.toml".text = ''
    schema = 1
    id = "hide-omp-timers"
    name = "隐藏 OMP 实时计时器"
    version = "1.0.0"
    window = "window.luau"
  '';
  xdg.configFile."tern/plugins/hide-omp-timers/window.luau".text = ''
    tern.css("timers", [[
    .sf-dock [data-role="omp.working"] .sf-elapsed,
    [data-surface^="omp"] .sf-tool.st-running .sf-elapsed {
      display: none;
    }
    ]])
  '';

  systemd.user.services.vaultwarden-backup-pull = {
    Unit.Description = "Pull j1900 Vaultwarden backup";
    Service = {
      Type = "oneshot";
      ExecStart = lib.getExe vaultwardenBackupPull;
    };
  };
  systemd.user.timers.vaultwarden-backup-pull = {
    Unit.Description = "Daily pull of j1900 Vaultwarden backup";
    Timer = {
      OnCalendar = "*-*-* 23:30:00"; # j1900 23:00 备份之后
      Persistent = true; # apollo 关机错过时开机补跑
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
