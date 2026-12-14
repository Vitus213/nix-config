{
  catppuccin,
  pkgs,
  myvars,
  ...
}:
let
  theme = myvars.theme;
  ports = catppuccin.packages.${pkgs.stdenv.hostPlatform.system};
  # 上游已提交各配色的 TOML，求值 home.file 时无需构建 Whiskers。
  starshipSource = builtins.fetchTarball {
    url = builtins.head ports.starship.src.urls;
    sha256 = ports.starship.src.outputHash;
  };
in

{
  # https://github.com/catppuccin/nix
  # 上游已修复 VSCode 主题的 pnpm 10 构建，直接使用其默认来源。
  imports = [
    catppuccin.homeModules.catppuccin
  ];

  catppuccin = {
    # Keep current default enrollment explicit for catppuccin/nix 27.05 semantics.
    enable = true;
    autoEnable = true;
    inherit (theme) flavor accent;
    sources = ports // {
      starship = "${starshipSource}/themes";
    };
  };
}
