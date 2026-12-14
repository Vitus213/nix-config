# Overlays

这个目录存放 NixOS 和 nix-darwin 共享的 nixpkgs overlays。

## 结构

```text
overlays/
├── default.nix
├── darwin-apps/
├── delta/
├── fcitx5/
├── niri/
├── noctalia/
├── slack/
├── stably-orca/
├── wechat/
├── tern/
├── wemeet/
└── xwayland-satellite/
```

## 当前 overlay

- `default.nix`: overlays 入口，导入当前目录下的 overlay
- `darwin-apps/`: 仅在 Darwin 覆盖 QQ `7.0.5`、网易云音乐 `3.1.14.3459`、Type4Me `2.8.0`
  和 Magpie 桌面端 `0.1.5458`，固定官方二进制及 SHA-256，并保留应用签名。
- `fcitx5/`: 仅让 `fcitx5-rime` 使用上游 `pkgs.rime-ice`，不再覆盖全局
  `rime-data`；macOS 直接消费同一上游包。
- `niri/`: 为 Niri `26.04` 回移两项修复：上游 PR #1791 的 ScreenCast SHM 回退（修复腾讯会议等客户端
  `no more input formats`，见 `documents/tencent-meeting.md`），以及 vendored Smithay 的
  `Smithay/smithay#2319`（`niri-wm/niri#4885`），在拒绝无焦点客户端 `set_selection` 时发送
  `cancelled`，避免微信（Qt 5.15 Wayland）、Chromium/Electron 等应用永久锁死旧剪贴板缓存。
- `noctalia/`: 复用固定官方 Noctalia 包，使用正式 PAM helper 和 `pam_service=noctalia-lock`
  构建选项，只保留工作区状态 C++ 补丁；详见 `documents/noctalia-v5.md`。
- `slack/`: 复用上游 Linux DEB 配方，把版本固定到 4.53.287（Electron
  45.2.3，含隐藏窗口导出崩溃修复），并在构建期修补 `app.asar`，让主进程剪贴板写入走 `wl-copy`
  以绕开 niri 焦点校验导致的锁死；nixpkgs 自带该版本后仍需保留补丁，直至上游修复；详见
  `documents/work-apps.md`。
- `stably-orca/`: 把 Orca 官方 Linux
  AppImage 封装进 FHS 沙箱（`appimageTools.wrapAppImage`），只读挂载 `/etc/agenix`，桌面入口为
  `orca`；仅 x86_64-linux；详见 `documents/orca.md`。
- `wechat/`: 复用上游 Linux
  DEB 配方与 WMPF 修复，主窗口使用原生 Wayland/text-input-v3，内置网页引擎 WeChatAppEx 固定 X11；详见
  `documents/linux-im-apps.md`。
- `delta/`: 适配上游输入提供的包名与平台入口。
- `tern/`:
  Linux 提供启动器、运行库与桌面入口，用户目录中的官方程序自行更新。macOS 固定签名应用版本。见
  [Tern 安装与配置](../documents/tern-research.md)。
- `wemeet/`: 统一腾讯会议 XWayland 启动入口，以本地 portal/PipeWire/EGL 采集库替换旧 hook，适配 xwayland-satellite 共享边框，并定制固定 x86-64 版本的原生配色；录制与功能验收边界见
  `documents/tencent-meeting.md`。
- `xwayland-satellite/`: 基于上游 PR #431（含 `DzmingLi#1` 与合入 `main@6f6b617` 的
  `DzmingLi#2`），在 Wayland ↔ X11 双向剪贴板桥接优先使用 `ext-data-control-v1`，修复 `0.8.3`
  在 X11 失去焦点后写剪贴板导致的同步锁死（`#485`），保障 Chrome（`--ozone-platform=x11`）等 XWayland 应用的文本与图片复制粘贴。

ccusage、croc 直接使用更新后的 nixpkgs；未被本仓库消费的 Magpie
overlay 已退役，J1900 网关和 OMP 客户端配置不变。

## 参考

- [Overlays - NixOS Wiki](https://wiki.nixos.org/wiki/Overlays)
