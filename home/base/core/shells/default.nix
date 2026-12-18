{
  config,
  lib,
  pkgs,
  ...
}:
let
  shellAliases = {
    agy = "agy --dangerously-skip-permissions";
    agy-astra = "agy-astra --dangerously-skip-permissions";
    urldecode = "python3 -c 'import sys, urllib.parse as ul; print(ul.unquote_plus(sys.stdin.read()))'";
    urlencode = "python3 -c 'import sys, urllib.parse as ul; print(ul.quote_plus(sys.stdin.read()))'";

    # athena 有线网卡魔术包唤醒（需与 athena 在同一局域网 192.168.100.0/24）
    wake-athena = "${pkgs.wakeonlan}/bin/wakeonlan -i 192.168.100.255 00:e2:69:8a:78:ce";
  };

  localBin = "${config.home.homeDirectory}/.local/bin";
  bunBin = "${config.home.homeDirectory}/.cache/.bun/bin";
  bunDefaultBin = "${config.home.homeDirectory}/.bun/bin";
  goBin = "${config.home.homeDirectory}/go/bin";
  rustBin = "${config.home.homeDirectory}/.cargo/bin";
  npmBin = "${config.home.homeDirectory}/.npm/bin";
  workAliasesFile = "${config.home.homeDirectory}/.secrets/alias-for-work.nushell";
in
{
  programs.bash = {
    enable = true;
    enableCompletion = true;
    bashrcExtra = ''
      export PATH="$PATH:${localBin}:${bunBin}:${bunDefaultBin}:${goBin}:${rustBin}:${npmBin}"
    '';
  };

  # 只对 bash/zsh 这类传统 shell 生效，Nushell PATH 在 config.nu 中直接维护。
  home.shellAliases = shellAliases;

  programs.nushell = {
    enable = true;
    # Session environment is inherited; PATH is maintained in config.nu.
    loadSessionVariables = false;
    # Nushell follows XDG on this host, so keep the generated config where `nu`
    # actually resolves `$nu.config-path`.
    configDir = "${config.xdg.configHome}/nushell";
    configFile.source = ./config.nu;
    # 条件加载经 agenix 软链到 ~/.secrets/ 的工作别名，兼容无密钥主机（如 generic/hestia）。
    extraConfig = lib.mkBefore ''
      const work_aliases = "${workAliasesFile}"
      source (if ($work_aliases | path exists) { $work_aliases } else { null })
    '';
    inherit shellAliases;
  };
}
