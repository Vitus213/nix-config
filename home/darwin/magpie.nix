{
  config,
  pkgs,
  lib,
  ...
}:
let
  configDir = "${config.xdg.configHome}/magpie";
in
{
  # 桌面端默认会读取本机其他 agent 的订阅登录并可能刷新其凭据，还会自更新。
  # 文件保持可写：只合并这两个键，保留 GUI 保存的其他偏好。
  home.activation.magpieSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    magpie_cfg=${lib.escapeShellArg configDir}
    run mkdir -p "$magpie_cfg"
    magpie_settings="$magpie_cfg/settings.json"
    magpie_tmp="$(mktemp "$magpie_cfg/.settings.XXXXXX")"
    if [ -f "$magpie_settings" ]; then
      ${lib.getExe pkgs.jq} '. + {noAccountDiscovery: true, noAutoUpdate: true}' "$magpie_settings" > "$magpie_tmp"
    else
      printf '{"noAccountDiscovery": true, "noAutoUpdate": true}\n' > "$magpie_tmp"
    fi
    run install -m 600 "$magpie_tmp" "$magpie_settings"
    rm -f "$magpie_tmp"
  '';
}
