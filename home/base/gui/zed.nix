{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.modules.zed;
  mkOutOfStoreSymlink = config.lib.file.mkOutOfStoreSymlink;

  # Zed 的 rust-analyzer 启动器：项目带 flake.nix 时先载入该 flake 的 devShell 环境
  # （rustup、clang、pkg-config 等），再执行 rust-analyzer；否则直接执行。
  zedRustAnalyzer = pkgs.writeShellScriptBin "zed-rust-analyzer" ''
    set -euo pipefail

    plain="${pkgs.rust-analyzer}/bin/rust-analyzer"
    nix="${pkgs.nix}/bin/nix"

    # Zed 以项目根目录为 cwd 启动语言服务器：向上找最近的 flake.nix，到 git 顶层为止。
    dir="$PWD"
    root=""
    while [ "$dir" != "/" ]; do
      if [ -f "$dir/flake.nix" ]; then
        root="$dir"
        break
      fi
      if [ -e "$dir/.git" ]; then
        break
      fi
      dir="$(dirname "$dir")"
    done

    if [ -n "$root" ] && [ -z "''${ZED_RUST_ANALYZER_NO_NIX:-}" ]; then
      # print-dev-env 不构建 devShell 的输入，先用 nix develop 补齐；失败则退回系统环境。
      "$nix" develop "$root" --no-update-lock-file --command true >/dev/null 2>&1 || true
      if env_code="$("$nix" print-dev-env "$root" --no-update-lock-file)"; then
        # shellHook 的输出改走 stderr，保持 stdout 只留给 LSP 协议。
        exec "$BASH" -c '
          set +eu
          exec 3>&1
          eval "$1" 1>&2
          shift
          exec "$@" 1>&3 3>&-
        ' zed-rust-analyzer "$env_code" "$plain" "$@"
      fi
    fi
    exec "$plain" "$@"
  '';
in
{
  options.modules.zed.settingsFile = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "仓库根目录相对路径，指向可写的 Zed settings.json（JSONC）；null 表示不托管。";
  };

  config = lib.mkIf (cfg.settingsFile != null) {
    home.packages = [ zedRustAnalyzer ];

    # Zed 会自行改写 settings.json（主题选择器等开关），所以链接到仓库内的可写文件，而不是只读 store。
    xdg.configFile."zed/settings.json" = {
      source = mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/${cfg.settingsFile}";
      force = true;
    };

    # 首次接管：本机原有的非托管文件改名为 settings.json.home-manager.backup，做法与 npmrc 一致。
    home.activation.backupExistingZedSettings =
      lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ]
        ''
          target="${config.xdg.configHome}/zed/settings.json"
          if [ -L "$target" ]; then
            case "$(${pkgs.coreutils}/bin/readlink "$target")" in
              /nix/store/*-home-manager-files/.config/zed/settings.json) target="" ;;
            esac
          fi
          if [ -n "$target" ] && { [ -e "$target" ] || [ -L "$target" ]; }; then
            backup="$target.home-manager.backup"
            if [ -e "$backup" ] || [ -L "$backup" ]; then
              echo "Refusing to replace existing Zed settings backup: $backup" >&2
              false
            else
              run ${pkgs.coreutils}/bin/mv -- "$target" "$backup"
            fi
          fi
        '';
  };
}
