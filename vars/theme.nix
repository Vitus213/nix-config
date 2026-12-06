let
  name = "catppuccin";
  flavor = "mocha";
  accent = "pink";
in
{
  inherit name flavor accent;
  # catppuccin-gtk 与 catppuccin-kvantum 共用的主题目录名
  themeName = "${name}-${flavor}-${accent}";

  terminalFont = {
    family = "Maple Mono NF CN";
    size = 13;
  };
}
