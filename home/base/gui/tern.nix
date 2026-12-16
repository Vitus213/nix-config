{
  config,
  pkgs,
  lib,
  ...
}:
let
  supported = builtins.elem pkgs.stdenv.hostPlatform.system [
    "x86_64-linux"
    "aarch64-darwin"
  ];
  # Linux 的原版程序可自更新，macOS 的签名应用仍由 Nix 管理。
  autoUpdate = builtins.toJSON pkgs.stdenv.hostPlatform.isLinux;
  configDir =
    if pkgs.stdenv.hostPlatform.isDarwin then
      "${config.home.homeDirectory}/Library/Application Support/Tern"
    else
      "${config.xdg.configHome}/tern";
in
{
  home.packages = lib.optionals supported [ pkgs.tern-stencil ];
  # macOS 保留固定入口：AeroSpace 自启动、Dock 和 Tern 远程服务都按这个路径找到应用，
  # 每次切换后由 Home Manager 指向新的 store 路径。
  home.file."Applications/Tern.app" = lib.mkIf (supported && pkgs.stdenv.hostPlatform.isDarwin) {
    source = "${pkgs.tern-stencil}/Applications/Tern.app";
  };

  # 保留 GUI 保存的其他偏好，终端命令由 shell 处理。
  home.activation.ternSettings = lib.mkIf supported (
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      tern_config=${lib.escapeShellArg configDir}
      run mkdir -p "$tern_config"
      tern_settings="$tern_config/settings.json"
      (
        tern_tmp="$(mktemp)"
        trap 'rm -f "$tern_tmp"' EXIT
        tern_input=/dev/null
        if [ -f "$tern_settings" ]; then tern_input="$tern_settings"; fi
        ${lib.getExe pkgs.jq} -es '(.[0] // {}) | .auto_update = ${autoUpdate} | .agents.auto_acp = false' \
          "$tern_input" > "$tern_tmp"
        run install -m 600 "$tern_tmp" "$tern_settings"
      )
    ''
  );
}
