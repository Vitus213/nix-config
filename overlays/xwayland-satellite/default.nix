_: _: prev:
prev.lib.optionalAttrs prev.stdenv.hostPlatform.isLinux {
  # xwayland-satellite 0.8.3 仅通过受焦点约束的 wl_data_device 桥接剪贴板：
  # X11 客户端在失去 Wayland 焦点后写入 CLIPBOARD 会把内部状态锁死在 X11 所有者，
  # 导致 Chrome（--ozone-platform=x11）等 XWayland 应用与 Wayland 剪贴板同步失效（#485）。
  # 使用上游 PR #431（含 DzmingLi#1 与合入 main@6f6b617 的 DzmingLi#2，双向优先使用
  # ext-data-control-v1）。待上游发布包含 #431 的正式版并进入 nixpkgs 后删除此 overlay。
  xwayland-satellite =
    let
      version = "0.8.3-unstable-2026-12-05";
      src = prev.fetchFromGitHub {
        owner = "ParticleG";
        repo = "xwayland-satellite";
        rev = "e506e822f67edb96e0b152e480c1ceace0170a8d";
        hash = "sha256-X1ysc8jpk0eM4j0Hl9WpOeFR6sob3SfAggWGswgfyKI=";
      };
    in
    prev.xwayland-satellite.overrideAttrs (old: {
      inherit version src;
      cargoDeps = prev.rustPlatform.fetchCargoVendor {
        inherit src;
        name = "${old.pname}-${version}-vendor";
        hash = "sha256-oRvXq4lzVEoa1cUCmGyiJ814ZJnL9ouOGs85tHMqndM=";
      };
    });
}
