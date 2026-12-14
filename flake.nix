{
  description = "Vitus213's nix configuration for NixOS, nix-darwin and home-manager";

  outputs = inputs: import ./outputs inputs;

  # the nixConfig here only affects the flake itself, not the system configuration!
  # https://nix.dev/manual/nix/latest/command-ref/new-cli/nix3-flake#flake-format
  nixConfig = {
    # substituers will be appended to the default substituters when fetching packages
    extra-substituters = [
      "https://mirror.sjtu.edu.cn/nix-channels/store"
      "https://nix-community.cachix.org"
      "https://tail.cachix.org"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "tail.cachix.org-1:8wrCmBbcfPfvYdZ3b/bmkcPqs0AukBJug08DIBu19Ao="
    ];
  };

  inputs = {
    # 系统与用户环境
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # for WSL (Windows Subsystem for Linux)
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # for macos
    nixpkgs-darwin.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:lnl7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs-darwin";
    };

    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # https://github.com/catppuccin/nix
    catppuccin = {
      url = "github:catppuccin/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    preservation = {
      url = "github:nix-community/preservation";
    };

    refind-minimal = {
      url = "github:evanpurkhiser/rEFInd-minimal";
      flake = false;
    };

    # secrets management
    agenix = {
      # lock with git commit at May 18, 2025
      url = "github:ryantm/agenix/4835b1dc898959d8547a871ef484930675cb47f1";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.darwin.follows = "nix-darwin";
      inputs.home-manager.follows = "home-manager";
    };

    # add git hooks to format nix code before commit
    pre-commit-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # 桌面与应用
    nixpak = {
      url = "github:nixpak/nixpak";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Zen Browser —— 垂直标签栏 Firefox 开源分支，社区 flake 打包（上游每日自动更新）。
    # 仅提供 x86_64-linux / aarch64-linux，用于 home/linux GUI 链。
    zen-browser = {
      url = "github:youwen5/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Delta —— Zed 团队的多人 agent 编码环境，官方 Nix 打包（仅 Linux）。
    # 二进制闭源（unfree），版本随 flake.lock；更新：nix flake update delta。
    delta = {
      url = "github:zed-industries/delta-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Antigravity CLI（agy）—— Google 官方闭源二进制，经社区 flake 打包；Linux 版自带
    # 终端沙箱对 Nix store 的适配。供 Orca 的 Antigravity agent 使用；更新：nix flake update antigravity-nix。
    antigravity-nix = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Noctalia 保留上游自己的 nixpkgs；PAM helper 使用正式实现。
    noctalia.url = "github:noctalia-dev/noctalia/6bcea5968d17b7750e27f19f1827dce1a31bbc98";
    noctalia-plugins = {
      url = "github:noctalia-dev/community-plugins/33d7ba696a6644016ae3c0706c0b5fcf066e42e8";
      flake = false;
    };

    nu_scripts = {
      url = "github:nushell/nu_scripts";
      flake = false;
    };

    # 个人项目与资源

    # Voiceless 语音输入（替代 Type4Me），远程 flake 锁定已验证提交。
    # nixpkgs-voiceless 固定到 voiceless 自身 flake.lock 验证过的提交，避免主仓库
    # nixpkgs 更新时 sherpa-onnx/onnxruntime 依赖漂移、本机源码重编译。
    voiceless = {
      url = "github:Vitus213/voiceless";
      inputs.nixpkgs.follows = "nixpkgs-voiceless";
    };
    nixpkgs-voiceless.url = "github:NixOS/nixpkgs/e73de5be04e0eff4190a1432b946d469c794e7b4";

    # tailctl（TaiL v2）：niri 时间采集 + ActivityWatch 终端看板，Rust 单二进制。
    tailctl = {
      url = "github:Vitus213/TaiL";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # my private secrets repository.
    mysecrets = {
      url = "git+https://github.com/Vitus213/my-secrets.git";
      flake = false;
    };

    # my wallpapers
    wallpapers = {
      url = "github:Vitus213/wallpapers";
      flake = false;
    };
  };
}
