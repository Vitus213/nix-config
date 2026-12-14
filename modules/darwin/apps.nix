{
  config,
  lib,
  pkgs,
  ...
}:
##########################################################################
#
#  Install all apps and packages here.
#
#  NOTE: You can find all available options in:
#    https://nix-darwin.github.io/nix-darwin/manual/
#
##########################################################################
let
  # Homebrew Mirror
  # NOTE: is only useful when you run `brew install` manually! (not via nix-darwin)
  homebrew_mirror_env = {
    # nju mirror（2026-08-28 起启用；tuna/bfsu 的 bottles/git/pypi 端点实测 403 已失效）
    HOMEBREW_API_DOMAIN = "https://mirror.nju.edu.cn/homebrew-bottles/api";
    HOMEBREW_BOTTLE_DOMAIN = "https://mirror.nju.edu.cn/homebrew-bottles";
    HOMEBREW_BREW_GIT_REMOTE = "https://mirror.nju.edu.cn/git/homebrew/brew.git";
    HOMEBREW_CORE_GIT_REMOTE = "https://mirror.nju.edu.cn/git/homebrew/homebrew-core.git";
    HOMEBREW_PIP_INDEX_URL = "https://mirror.nju.edu.cn/pypi/web/simple";

  };

  homebrew_env_script = lib.attrsets.foldlAttrs (
    acc: name: value:
    acc + "\nexport ${name}=${value}"
  ) "" homebrew_mirror_env;
in
{
  # 固定官方二进制的 Darwin GUI 包，替代手工安装。
  environment.systemPackages = with pkgs; [
    qq
    neteasemusic
    type4me
    magpie-desktop
  ];

  environment.variables = {
    # Fix https://github.com/nix-darwin/nix-darwin/wiki/Terminfo-issues
    TERMINFO_DIRS = map (path: path + "/share/terminfo") config.environment.profiles ++ [
      "/usr/share/terminfo"
    ];
  }
  # Set variables for you to manually install homebrew packages.
  // homebrew_mirror_env;

  # Set environment variables for nix-darwin before run `brew bundle`.
  system.activationScripts.homebrew.text = lib.mkBefore ''
    echo >&2 '${homebrew_env_script}'
    ${homebrew_env_script}
  '';

  # Create /etc/zshrc that loads the nix-darwin environment.
  # this is required if you want to use darwin's default shell - zsh
  programs.zsh.enable = true;
  environment.shells = [
    pkgs.zsh
    pkgs.nushell # my custom shell
  ];

  # homebrew need to be installed manually, see https://brew.sh
  # https://github.com/nix-darwin/nix-darwin/blob/master/modules/homebrew.nix
  homebrew = {
    enable = true;

    onActivation = {
      # rebuild 时不联网更新或升级：下载失败会让整个激活失败。
      # 更新已声明的软件用 `brew update && brew bundle upgrade`。
      autoUpdate = false;
      upgrade = false;
      # 以声明为准卸载未声明的 formula、cask 和 tap，保留个人数据。
      cleanup = "uninstall";
    };

    global.brewfile = true;

    taps = [
      "nikitabobko/tap" # aerospace - an i3-like tiling window manager for macOS
      "stablyai/orca" # Orca 官方 tap
    ];

    brews = [
      "bash" # artemis 当前的 SSH 登录 shell：/opt/homebrew/bin/bash
      "wget" # download tool
      "curl" # no not install curl via nixpkgs, it's not working well on macOS!
      "aria2" # download tool
      # https://github.com/rgcr/m-cli
      "m-cli" #  Swiss Army Knife for macOS
      # commands like `gsed` `gtar` are required by some tools
      "gnu-sed"
      "gnu-tar"
    ];

    # FlClash 的 tap 和 trusted cask 由 artemis 主机声明，避免重复安装。
    casks = [
      "squirrel-app" # 中文输入法
      "wetype" # 微信输入法；装进 /Library/Input Methods，首次需在有管理员权限的终端手动装
      "zen" # 浏览器
      "google-chrome" # 浏览器
      "zed" # 代码编辑器
      "stablyai/orca/orca" # Orca：多 agent 编排桌面应用；名字带 tap，裸 orca 是另一个 Plotly 应用
      "nikitabobko/tap/aerospace" # 窗口管理
      "ghostty" # 终端
      "tailscale-app" # 远程连接
      "stats" # 菜单栏系统状态
      "jordanbaird-ice" # 菜单栏管理
      "notion" # 笔记与文档
      "obsidian" # 笔记

      "wechat" # 微信
      "feishu" # 飞书
      "tencent-meeting" # 腾讯会议
      "iina" # 视频播放器
      "ente-auth" # 两步验证
      "typora" # Markdown 编辑器
      "localsend" # 局域网传文件
      "shottr" # 截图与标注
      "maccy" # 剪贴板历史
    ];
  };
}
