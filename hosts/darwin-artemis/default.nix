{
  pkgs,
  ...
}:
let
  hostname = "artemis";
in
{
  imports = [
    ../../secrets/flclash.nix
    ../_shared/agy.nix
  ];

  system.activationScripts.postActivation.text = ''
    # macOS 的 CLI 在系统 Application Support 下读取策略。
    (
      dir='/Library/Application Support/Antigravity'
      target="$dir/admin_settings.json"
      /bin/mkdir -p "$dir" || exit 1
      if [ ! -e "$target" ] && [ ! -L "$target" ]; then
        /bin/ln -s /etc/antigravity/admin_settings.json "$target"
      elif [ "$(/usr/bin/readlink "$target")" != /etc/antigravity/admin_settings.json ]; then
        echo "Refusing to replace unmanaged $target" >&2
        exit 1
      fi
    )
  '';

  networking.hostName = hostname;
  networking.computerName = hostname;
  system.defaults.smb.NetBIOSName = hostname;

  homebrew.taps = [ "chen08209/tap" ];
  homebrew.casks = [
    {
      name = "chen08209/tap/flclash";
      trusted = true;
    }
  ];

  # 让代理和 omp 自行切换系统；规则随配置生成，不再手工写 /etc/sudoers.d。
  # 只放行不带参数的 darwin-rebuild switch（每代 store 路径哈希变化，用通配）
  security.sudo.extraConfig = ''
    vitus ALL=(ALL) NOPASSWD: /nix/store/*/bin/darwin-rebuild switch
  '';
  environment.systemPackages = with pkgs; [
    colima
    docker
  ];

  # Start the existing Colima profile on login for its persistent Redis container.
  launchd.user.agents.colima.serviceConfig = {
    ProgramArguments = [
      "${pkgs.colima}/bin/colima"
      "start"
    ];
    RunAtLoad = true;
    ProcessType = "Background";
    StandardOutPath = "/tmp/colima.log";
    StandardErrorPath = "/tmp/colima.log";
  };
}
