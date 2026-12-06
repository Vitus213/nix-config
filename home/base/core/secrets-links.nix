{
  config,
  lib,
  pkgs,
  osConfig ? null,
  ...
}:
let
  mkSymlink = config.lib.file.mkOutOfStoreSymlink;

  # 当前主机声明的全部 agenix secret 及其运行时路径：
  # 独立 Home Manager 读自身 agenix 模块，NixOS / darwin 读系统级 agenix 模块。
  # Home Manager 模块给的是字面量 `${XDG_RUNTIME_DIR}`，由 agenix 服务脚本在运行时展开；
  # 软链目标必须是具体路径，沿用 secrets/home.nix 的 /run/user/1000/agenix。
  hmRuntimePath = path: lib.replaceStrings [ "\${XDG_RUNTIME_DIR}" ] [ "/run/user/1000" ] path;

  secrets =
    if config.modules.secrets.home.enable or false then
      builtins.mapAttrs (_: secret: hmRuntimePath secret.path) config.age.secrets
    else if osConfig != null && osConfig ? age && osConfig.age ? secrets then
      builtins.mapAttrs (name: _: osConfig.age.secrets.${name}.path) osConfig.age.secrets
    else
      { };

  # 已有的同名手工文件先挪到 <name>.home-manager.backup，再由 linkGeneration 建链。
  backupExisting =
    name:
    let
      runtimePath = secrets.${name};
    in
    ''
      target="${config.home.homeDirectory}/.secrets/${name}"
      if [ -L "$target" ]; then
        case "$(${pkgs.coreutils}/bin/readlink "$target")" in
          /nix/store/*-home-manager-files/.secrets/${name}|"${runtimePath}")
            target=""
            ;;
        esac
      fi
      if [ -n "$target" ] && { [ -e "$target" ] || [ -L "$target" ]; }; then
        backup="$target.home-manager.backup"
        if [ -e "$backup" ] || [ -L "$backup" ]; then
          echo "Refusing to replace existing backup: $backup" >&2
          false
        else
          run ${pkgs.coreutils}/bin/mv -- "$target" "$backup"
        fi
      fi
    '';
in
{
  # ~/.secrets/<name> 一律是指向 agenix 运行时文件的软链，明文不落 home。
  home.file = lib.mapAttrs' (
    name: path:
    lib.nameValuePair ".secrets/${name}" {
      source = mkSymlink path;
      force = true;
    }
  ) secrets;

  home.activation.backupExistingSecretLinks =
    lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ]
      (lib.concatStringsSep "\n" (builtins.map backupExisting (builtins.attrNames secrets)));
}
