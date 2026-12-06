_:
# 锁定的 nixpkgs 仍是 Slack 4.51.180（Electron 43.1.1）：隐藏窗口弹原生对话框时导出无 xdg_toplevel
# 角色的 surface，niri 拒绝后 Chromium CHECK 崩溃（Chromium 576731833，Electron 45.2.2 修复）。
# 固定 deb 并修补主进程和渲染器剪贴板写入；升级版本时同步检查 patch-clipboard.py 的布局断言。
(_: prev: {
  slack =
    if prev.stdenv.hostPlatform.isLinux then
      (prev.callPackage (prev.path + "/pkgs/by-name/sl/slack/linux.nix") {
        pname = "slack";
        version = "4.53.287";
        src = prev.fetchurl {
          url = "https://downloads.slack-edge.com/desktop-releases/linux/x64/4.53.287/slack-desktop-4.53.287-amd64.deb";
          hash = "sha256-wgV/Ih5BJ1t+rcW2WO3AAolGa2+1XJEsWJSDH2kA+Wk=";
        };
        passthru = prev.slack.passthru;
        meta = prev.slack.meta;
      }).overrideAttrs
        (old: {
          nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.python3 ];
          postFixup = (old.postFixup or "") + ''
            python3 ${./patch-clipboard.py} \
              "$out/lib/slack/resources/app.asar" \
              ${./wayland-clipboard.cjs} \
              ${./renderer-clipboard.js} \
              ${prev.wl-clipboard}/bin/wl-copy
          '';
        })
    else
      prev.slack;
})
