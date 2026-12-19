{
  pkgs,
  myvars,
  config,
  lib,
  mysecrets,
  ...
}:
#############################################################
#
#  Athena - 实体机：开发机 + 家庭服务（接替 j1900），平时 SSH 远程使用，
#  保留与 apollo 相同的 niri 桌面，需要时直接接显示器。
#  MS-H610M + i5-12400F（无核显）+ RTX 4060，与 Windows 双系统。
#
#############################################################
let
  muslCc = pkgs.pkgsCross.musl64.stdenv.cc;
  # BoxLite Runner keeps volume mounts in systemd-run --scope units across restarts.
  transientScopeRule = ''
    polkit.addRule(function(action, subject) {
      var unit = action.lookup("unit") || "";
      // Only systemd-run's run-p<pid>-i<n>.scope names. Avoid regex in polkit's JS engine.
      var isDigits = function(text) {
        for (var i = 0; i < text.length; i++) {
          var c = text.charCodeAt(i);
          if (c < 48 || c > 57)
            return false;
        }
        return text.length > 0;
      };
      var isTransientScope = function(unit) {
        if (unit.indexOf("run-p") !== 0 || !unit.endsWith(".scope"))
          return false;
        var middle = unit.slice(5, -6).split("-");
        return middle.length === 2
          && isDigits(middle[0])
          && middle[1].charAt(0) === "i"
          && isDigits(middle[1].slice(1));
      };
      if (action.id === "org.freedesktop.systemd1.manage-units"
          && isTransientScope(unit)
          && subject.isInGroup("wheel")) {
        return polkit.Result.YES;
      }
    });
  '';
in
{
  imports = [
    ./hardware-configuration.nix
    ../_shared/nvidia.nix
    ../_shared/agy.nix
    ../../secrets/flclash.nix
    ./services.nix
    ./hindsight.nix
    ../_shared/limine.nix
    # 家庭局域网的流量不绕行 Tailscale 子网路由（J1900 宣告 192.168.100.0/24）
    ../_shared/lan-bypass-tailscale.nix
  ];

  # Match Windows' default RTC behavior for dual boot.
  time.hardwareClockInLocalTime = true;

  age.secrets.cnb-token = lib.mkIf config.modules.secrets.desktop.enable {
    file = "${mysecrets}/cnb-token.age";
    owner = myvars.username;
    mode = "0400";
  };

  boot.loader.limine = {
    # 与 Windows 共用 300 MiB 的 ESP。
    maxGenerations = 3;
    extraEntries = ''
      /Windows
          protocol: efi
          path: guid(5c42c1e7-9083-4bcb-9c93-1afc574f0744):/EFI/Microsoft/Boot/bootmgfw.efi
    '';
  };

  # 有线网卡（RTL8111）魔术包唤醒，还需 BIOS 打开 PCIe 唤醒并关闭 ErP。
  networking.interfaces.enp2s0.wakeOnLan.enable = true;

  # 开发机基础工具链（编辑器、git、curl 等已由 modules/base/packages.nix 提供）
  environment.systemPackages = with pkgs; [
    gcc
    python3
    nodejs_22
    go
    protobuf
    gperf
    (writeShellApplication {
      name = "cnb-pull";
      runtimeInputs = [
        coreutils
        podman
      ];
      text = ''
        if [[ $# != 1 || $1 != docker.cnb.cool/?* ]]; then
          echo 'Usage: cnb-pull docker.cnb.cool/REPOSITORY[:TAG|@DIGEST]' >&2
          exit 2
        fi
        umask 077
        dir=$(mktemp -d "''${XDG_RUNTIME_DIR:?}/cnb-pull.XXXXXXXX")
        trap 'rm -f -- "$dir/auth.json"; rmdir -- "$dir"' EXIT
        podman login --authfile "$dir/auth.json" --username cnb --password-stdin \
          docker.cnb.cool < /run/agenix/cnb-token
        podman pull --authfile "$dir/auth.json" "$1"
      '';
    })
    # Corepack shims read packageManager; pkgs.yarn would install Yarn Classic.
    corepack_22
    # Keep Home Manager's native cargo/rustc; expose only the rustup manager.
    (writeShellScriptBin "rustup" ''
      exec ${pkgs.rustup}/bin/rustup "$@"
    '')
    # Native gcc remains glibc; this command always targets x86_64 musl.
    (writeShellScriptBin "musl-gcc" ''
      exec ${muslCc}/bin/${muslCc.targetPrefix}cc "$@"
    '')
  ];

  modules.desktop.flclash.tun.enable = true;

  # BoxLite managed volumes and rootless bind mounts use FUSE allow_other.
  programs.fuse.userAllowOther = true;

  # Match the guest's primary group for files created on shared mounts.
  users.groups.${myvars.username}.gid = 1000;
  users.users.${myvars.username}.group = myvars.username;
  security.polkit.extraConfig = transientScopeRule;
  # polkitd may miss a change to the symlinked rules.d directory.
  systemd.services.polkit.restartTriggers = [ transientScopeRule ];

  # 从 apollo `just remote-host athena` 免密远程部署（ssh 同步 worktree + 目标机本地切换）：
  # - 放行 nixos-rebuild switch（每代 store 路径哈希变化，用通配；其余 sudo 照旧要密码）
  # - 保留 switch-to-configuration 免密，供只激活不更新 profile 的场景
  # - 远程 nix copy 闭包所需 trusted-users 已由 modules/base/nix.nix 全局提供
  security.sudo.extraRules = [
    {
      users = [ myvars.username ];
      commands = [
        {
          command = "/nix/store/*/bin/nixos-rebuild switch *";
          options = [ "NOPASSWD" ];
        }
        {
          command = "/nix/store/*/bin/switch-to-configuration *";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];

  # 常驻服务器：禁用挂起/休眠，避免空闲后自动睡眠导致 SSH 与家庭服务断开
  systemd.targets = {
    sleep.enable = false;
    suspend.enable = false;
    hibernate.enable = false;
    hybrid-sleep.enable = false;
  };

  # tailscaled 由 modules/nixos/desktop/networking/tailscale.nix 启用；已登录 scale.scutosc.cn，状态持久化于 /var/lib/tailscale

  # 不接显示器，开机直接进入 niri；自动登录不经过 PAM 认证，login keyring 需手动解锁
  modules.desktop.autoLogin.enable = true;

  # 首次安装（nixos-install）时的版本，之后不要改
  system.stateVersion = "26.05";
}
