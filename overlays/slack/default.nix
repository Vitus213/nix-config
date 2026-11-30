_:
# 锁定的 nixpkgs 仍是 Slack 4.51.180（Electron 43.1.1）：隐藏窗口弹原生对话框时导出无 xdg_toplevel
# 角色的 surface，niri 拒绝后 Chromium CHECK 崩溃（Chromium 576731833，Electron 45.2.2 修复）。
# 只替换上游 Linux 配方的 deb 源与版本号；nixpkgs 自带 ≥4.53.287 后删除此 overlay。
(_: prev: {
  slack =
    if prev.stdenv.hostPlatform.isLinux then
      prev.callPackage (prev.path + "/pkgs/by-name/sl/slack/linux.nix") {
        pname = "slack";
        version = "4.53.287";
        src = prev.fetchurl {
          url = "https://downloads.slack-edge.com/desktop-releases/linux/x64/4.53.287/slack-desktop-4.53.287-amd64.deb";
          hash = "sha256-wgV/Ih5BJ1t+rcW2WO3AAolGa2+1XJEsWJSDH2kA+Wk=";
        };
        passthru = prev.slack.passthru;
        meta = prev.slack.meta;
      }
    else
      prev.slack;
})
