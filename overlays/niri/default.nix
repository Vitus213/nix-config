_: _: prev:
# Niri 26.04 补丁：
# 1. 回移上游 PR #1791 的 ScreenCast SHM 回退，修复腾讯会议等客户端 no more input formats。
# 2. 对 vendored Smithay 应用 Smithay/smithay#2319（niri-wm/niri#4885）：拒绝无焦点客户端的
#    set_selection 时显式发送 cancelled，避免 Qt Wayland（微信）、Chromium/Electron 与
#    xwayland-satellite 误以为仍持有剪贴板所有权而永久忽略后续外部复制。
# Niri 升级包含两项修复后删除对应补丁。
prev.lib.optionalAttrs prev.stdenv.hostPlatform.isLinux {
  niri = prev.niri.overrideAttrs (oldAttrs: {
    patches = (oldAttrs.patches or [ ]) ++ [
      (prev.fetchurl {
        name = "niri-screencast-shm.patch";
        url = "https://github.com/niri-wm/niri/compare/9e72e4917ca31baf4010496bf7f4aaf78d34d236...3871a3cd76a4168b2dc7c3da880fbe2702bd8900.diff";
        hash = "sha256-s8pciMdiGahY6fsA87ZxeRwFA7LwIZ4/cb5OZD64baA=";
      })
    ];
    postPatch = (oldAttrs.postPatch or "") + ''
      patch -d "$cargoDepsCopy/source-git-0/smithay-0.7.0" -p1 < ${./smithay-cancel-denied-selection.patch}
    '';
  });
}
