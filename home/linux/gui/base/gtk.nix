{
  pkgs,
  myvars,
  ...
}:
let
  theme = myvars.theme;
in
{
  home.pointerCursor = {
    enable = true;
    gtk.enable = true;
    x11.enable = true;
    package = pkgs.bibata-cursors;
    name = "Bibata-Modern-Ice";
    size = 24;
  };

  # set dpi for 4k monitor
  xresources.properties = {
    # dpi for Xorg's font
    "Xft.dpi" = 150;
    # or set a generic dpi
    "*.dpi" = 150;
  };

  # GTK 3/4 configuration; GTK 2 is retired by the current package set.
  # gtk4.theme 显式置 null：新版 home-manager 要求对 gtk.theme → gtk4 的隐式传播
  # 做显式决策，否则每次求值打弃用警告。
  gtk = {
    enable = true;
    theme = {
      package = pkgs.catppuccin-gtk.override {
        variant = theme.flavor;
        accents = [ theme.accent ];
        size = "standard";
        tweaks = [ "rimless" ];
      };
      name = "${theme.themeName}-standard+rimless";
    };
    # GTK settings remain active when user-level Fontconfig rules are disabled.
    font = {
      name = "Noto Sans";
      package = pkgs.noto-fonts;
      size = 11;
    };

    gtk2.enable = false;
    gtk4.theme = null;
  };
}
