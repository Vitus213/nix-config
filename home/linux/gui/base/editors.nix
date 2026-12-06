{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.modules.desktop.forceX11Compat;
  mkSymlink = config.lib.file.mkOutOfStoreSymlink;
  # Zed 会自行改写 settings.json（主题选择器等开关），所以链接到仓库内的可写文件，而不是只读 store。
  zedSettingsPath = "${config.home.homeDirectory}/nix-config/home/linux/gui/base/zed-settings.json";

  vscodeCliArgs =
    lib.optionals cfg.enable [
      # Temporary stability workaround under niri:
      # keep VSCode on X11 backend to avoid Wayland event-buffer crashes.
      "--ozone-platform=x11" # 强制为x11输入法能正常显示输入法候选框，不会出现偏移
    ]
    ++ [
      # https://code.visualstudio.com/docs/configure/settings-sync#_recommended-configure-the-keyring-to-use-with-vs-code
      # For use with any package that implements the Secret Service API
      # (for example gnome-keyring, kwallet5, KeepassXC)
      "--password-store=gnome-libsecret"
    ];
in
{
  home.packages = [
    pkgs.zed-editor
    # Zed 的 ESLint 语言服务器：zed-settings.json 的 lsp.eslint.binary.path 指向它在
    # 用户 profile 里的 bin/vscode-eslint-language-server，避免 Zed 去 GitHub 下载并 npm 编译。
    pkgs.vscode-langservers-extracted
    # Delta：Zed 团队的多人 agent 编码环境（thread + DeltaDB），CLI 为 delta-zed；
    # 来自官方 delta-nix flake（经 overlays/delta 改名，避免与 git-delta 冲突）。
    pkgs.delta-zed
    pkgs.libreoffice # 开源办公套件，Wayland 原生，替代闭源 WPS
  ];

  xdg.configFile."zed/settings.json" = {
    source = mkSymlink zedSettingsPath;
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

  programs.vscode = {
    enable = true;
    package = pkgs.vscode.override {
      commandLineArgs = vscodeCliArgs;
    };
  };
}
