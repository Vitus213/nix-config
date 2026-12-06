_: _: prev:
prev.lib.optionalAttrs prev.stdenv.hostPlatform.isLinux {
  # 上游维护二进制来源、依赖和 WMPF 修复；主窗口保留 Wayland，内置网页引擎使用 X11。
  wechat = prev.wechat.overrideAttrs (old: {
    preFixup = (old.preFixup or "") + ''
      wrapProgramShell "$out/bin/wechat" \
        --set QT_QPA_PLATFORM wayland \
        --set QT_IM_MODULE text-input-unstable-v3
    '';
    postFixup = (old.postFixup or "") + ''
      # WMPF 4.1.13.26 无法完成 Wayland 初始化；追加参数覆盖微信传入的平台选择。
      wrapProgramShell "$out/opt/wechat/RadiumWMPF/runtime/WeChatAppEx" \
        --unset NIXOS_OZONE_WL \
        --set GDK_BACKEND x11 \
        --append-flag --ozone-platform=x11
    '';
  });
}
