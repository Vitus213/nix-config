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
  # （rustup、clang、pkg-config 等），再执行 rust-analyzer；否则 macOS 先套一层基础环境，Linux 直接执行。
  # macOS 的裸环境缺 libiconv 等链接设置，cargo 替 -sys crate 跑 build script 会全部失败。
  # 做法同 nix print-dev-env：让 stdenv 的钩子按交互 shell 的方式生效，再把环境导出成文件。
  # 导出时去掉 nix develop 也会忽略的变量（HOME、证书、NIX_ENFORCE_PURITY 等）和构建期专有的变量，
  # 它们保留调用方的值。
  zedRustAnalyzerBaseEnv =
    pkgs.runCommandNoCC "zed-rust-analyzer-base-env"
      {
        IN_NIX_SHELL = "impure";
        dontAddDisableDepTrack = true;
        buildInputs = [ pkgs.libiconv ];
        nativeBuildInputs = [
          pkgs.clang
          pkgs.cmake
          pkgs.gnumake
          pkgs.lld
          pkgs.pkg-config
          pkgs.protobuf
        ];
      }
      ''
        export -p | grep -v -E '^declare -x (BASHOPTS|HOME|NIX_BUILD_TOP|NIX_ENFORCE_PURITY|NIX_LOG_FD|NIX_REMOTE|PPID|SHELLOPTS|SSL_CERT_FILE|NIX_SSL_CERT_FILE|TEMP|TEMPDIR|TERM|TMP|TMPDIR|TZ|UID|XDG_DATA_DIRS|PWD|OLDPWD|SHLVL|USER|LOGNAME|USERNAME|out|args|builder|buildCommand|phases|stdenv|buildInputs|nativeBuildInputs)=' > "$out"
      '';

  zedRustAnalyzer = pkgs.writeShellScriptBin "zed-rust-analyzer" ''
    set -euo pipefail

    plain="${pkgs.rust-analyzer}/bin/rust-analyzer"
    nix="${pkgs.nix}/bin/nix"
    base_env="${lib.optionalString pkgs.stdenv.isDarwin zedRustAnalyzerBaseEnv}"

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
      # print-dev-env 会构建 devShell 的输入并打印环境，末尾的 shellHook 留到下面 eval 时执行；失败则退回系统环境。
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
    if [ -n "$base_env" ] && [ -z "''${ZED_RUST_ANALYZER_NO_NIX:-}" ]; then
      # 基础环境的工具排在前，cargo、rustc 仍从调用方的 PATH 取。
      exec "$BASH" -c '
        saved_path="$PATH"
        eval "$1" 1>&2
        export PATH="$PATH:$saved_path"
        shift
        exec "$@"
      ' zed-rust-analyzer "$(cat "$base_env")" "$plain" "$@"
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
