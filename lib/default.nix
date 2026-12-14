{ lib, ... }:
{
  scanPaths =
    dir:
    let
      isModule =
        name: type:
        (type == "directory" && builtins.pathExists (dir + "/${name}/default.nix"))
        || (name != "default.nix" && lib.hasSuffix ".nix" name);
    in
    lib.mapAttrsToList (name: _: dir + "/${name}") (lib.filterAttrs isModule (builtins.readDir dir));

  # 生成 Home Manager activation 备份片段：将已有的非托管文件挪为 `.home-manager.backup`，
  # 跳过已指向受管 glob/路径的软链，并拒绝覆盖既有备份。
  mkBackupExistingScript =
    {
      pkgs,
      target,
      managedPatterns ? [ ],
      managedPaths ? [ ],
      label ? "",
    }:
    let
      cases = managedPatterns ++ map lib.escapeShellArg managedPaths;
      refusePrefix =
        if label == "" then
          "Refusing to replace existing backup:"
        else
          "Refusing to replace existing ${label} backup:";
    in
    ''
      target=${lib.escapeShellArg target}
      ${lib.optionalString (cases != [ ]) ''
        if [ -L "$target" ]; then
          case "$(${pkgs.coreutils}/bin/readlink "$target")" in
            ${lib.concatStringsSep "|" cases})
              target=""
              ;;
          esac
        fi
      ''}
      if [ -n "$target" ] && { [ -e "$target" ] || [ -L "$target" ]; }; then
        backup="$target.home-manager.backup"
        if [ -e "$backup" ] || [ -L "$backup" ]; then
          echo ${lib.escapeShellArg refusePrefix} "$backup" >&2
          false
        else
          run ${pkgs.coreutils}/bin/mv -- "$target" "$backup"
        fi
      fi
    '';
}
