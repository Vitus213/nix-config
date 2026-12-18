# Zen Browser

## 当前配置如何工作

Zen Browser 是 Firefox 的开源分支，默认左侧垂直标签栏，面向大量标签页的使用场景：

- Workspaces：多组互相隔离的标签工作区
- Split View：同一窗口内 2~4 格分屏
- Compact Mode：地址栏并入侧栏，节省纵向空间
- Zen Mods：主题与界面定制

本仓库通过 flake input `zen-browser`（`github:youwen5/zen-browser-flake`，上游 GitHub
Actions 每日自动跟随 Zen 上游发布更新）安装官方 Linux 二进制，用 nixpkgs 风格的 `wrapFirefox`
封装。Linux 版本由 `flake.lock` 固定为
[1.26b](https://github.com/zen-browser/desktop/releases/tag/1.26b)，基于 Firefox 162.0。

Zen 是 Linux 默认浏览器，未通过 NixPak 沙箱运行。Google
Chrome 作为第二浏览器和网页 App 宿主，见[工作协作应用](./work-apps.md)。

## 安装入口

- flake input：`flake.nix` 的 `zen-browser`，`inputs.nixpkgs.follows = "nixpkgs"`
  与主 nixpkgs 共享系统库。
- 包安装：`home/linux/gui/base/browsers.nix`，引用
  `zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.default`。
- 工作区规则：`home/linux/gui/niri/conf/windowrules.kdl`，`app-id="zen"` 打开到 `2browser`
  工作区，窗口默认列宽为整个工作区（`default-column-width { proportion 1.0; }`），并以
  `open-maximized-to-edges true` 最大化到工作区边缘；保留 Noctalia 顶栏，不是 F11 全屏。

该 flake 只提供 `x86_64-linux` / `aarch64-linux` 包；macOS（artemis）改经 Homebrew cask `zen`
安装（`modules/darwin/apps.nix`），AeroSpace 按 bundle id `app.zen-browser.zen` 将窗口分配到
`2Browser` 工作区。

## Wayland 行为

- Zen 是 Firefox 内核，走 Wayland 原生后端（Firefox 121+ 默认），无需额外环境变量；仓库已有的
  `MOZ_ENABLE_WAYLAND=1` 与其兼容。
- Wayland app-id 为 `zen`（来自 desktop 文件
  `StartupWMClass=zen`、`--name zen`）。niri 据此匹配窗口规则。
- 中文输入（fcitx5-rime）候选框行为正常：Firefox 内核没有 Wayland IME 候选框错位问题。

## 开机铺满工作区

Zen 恢复会话时按 Firefox 的 `xulstore.json` 还原窗口尺寸，并以普通窗口状态启动；niri 26.04的
`open-maximized` 只把平铺列撑满，不会向客户端声明最大化，窗口回退时仍可能落到全局
`default-column-width`（比例 0.5），表现为开机后只占半屏。Zen 规则因此同时固定列宽为
`proportion 1.0` 并声明 `open-maximized-to-edges`：后者按 `non_exclusive_zone`
计算，顶栏保留但去掉间距；前者保证任何回退宽度都仍是整列。

验证：`niri validate`；用临时 profile 把 `xulstore.json` 写成 900×700、`sizemode=normal` 后启动
`zen --no-remote --profile <tmp> --name zen about:blank`，`niri msg windows` 中新窗口 `window_size`
约为 2045×1107（DP-1 2560×1440、缩放 1.24），`niri msg layers` 仍含
`noctalia-bar-main`。该规则由 niri 配置监听热加载，下次开机自启动即生效。

回滚：删除这两行，恢复为单独的 `open-maximized true`。

## 视频解码（HTML5 播放器）

Firefox 内核在 Linux 上自带的解码器（ffvpx）不含 H.264；H.264 需要运行时 `dlopen` 系统的
`libavcodec`。nixpkgs 的 `wrapFirefox` 读取浏览器包 passthru 的 `withFFmpeg`，为 `true`
时才把 ffmpeg 加入 wrapper 的 `LD_LIBRARY_PATH`，并按 Gecko 版本选择 `ffmpeg_8`/`ffmpeg_9`。

- nixpkgs 将该 passthru 由 `ffmpegSupport` 改名为 `withFFmpeg`（`gssSupport` 同步改为
  `withGSSAPI`）。zen-browser-flake
  1.21.14b 及更早的锁定版本仍用旧名，wrapper 中没有 ffmpeg，H.264 与 H.264
  MSE 均不可用，B 站等只提供 H.264 的站点会提示浏览器不支持 HTML5 播放器。上游已修复（[youwen5/zen-browser-flake#19](https://github.com/youwen5/zen-browser-flake/issues/19)），当前锁定版本已包含该修复。
- 快速确认：`grep -o '/nix/store/[^:]*ffmpeg[^:]*' "$(readlink -f "$(command -v zen)")"`
  应有输出；或在 Zen 打开 `about:support` 的“媒体”段，H264 应显示 `SWDEC` 或 `HWDEC`。
- apollo 的 NVIDIA 硬件解码依赖 `hosts/_shared/nvidia.nix` 与 `home/linux/gui/base/nvidia.nix`
  中已有的 `nvidia-vaapi-driver`、`LIBVA_DRIVER_NAME=nvidia` 与 `NVD_BACKEND=direct`。

## 更新方式

```bash
nix flake update zen-browser
nix eval .#evalTests
just local
```

系统切换后，已打开的 Zen 窗口仍可能运行旧版。退出整个浏览器后再打开，在 `about:support`
核对版本。升级前可备份 `~/.zen` 下的个人配置。回退时恢复原来的 `zen-browser`
锁定版本并重新构建，旧版若拒绝打开已升级的配置，使用升级前的备份。

## 验证方式

```bash
# apollo 主机含 Zen 的完整求值
nix eval .#nixosConfigurations.apollo.config.system.build.toplevel.drvPath

# 包构建与 desktop 文件（app-id）确认
nix build --no-link --print-out-paths 'github:youwen5/zen-browser-flake#zen-browser'
```

## 默认浏览器与自启动

Zen 目前是默认浏览器，由两处声明式配置共同决定：

- MIME 默认：`home/linux/gui/base/xdg/mime.nix` 的 `browser` 列表只有 `zen.desktop`；该模块强制写入
  `mimeapps.list`（`force = true`），运行时 `xdg-mime default` 的临时修改会在下次部署时被覆盖。
- `$BROWSER` 环境变量：`home/linux/base/shell.nix`，值为 `zen`。

登录自启动：`home/linux/gui/base/xdg/autostart.nix` 的 `xdg.autostart.entries` 使用 Zen flake
input 提供的 `zen.desktop` （`Exec=zen --name zen %U`，zen 二进制在用户 profile PATH 中）。

uBlock Origin 等扩展需首次启动后手动安装（Zen 支持 Firefox 全部附加组件）。

## 回滚

需要把默认浏览器切回 Firefox/Chrome 时：Linux 仍安装 Chrome 作为第二浏览器及网页 App 宿主；Firefox 已移除，macOS 当前仅声明 Zen
cask。

1. 恢复 MIME 默认浏览器：`home/linux/gui/base/xdg/mime.nix` 的 `browser` 列表加入
   `firefox.desktop`/`google-chrome.desktop`
2. 需要 Firefox 时，Linux 在 `hardening/nixpaks/` 恢复 `firefox.nix` 并在
   `hardening/nixpaks/default.nix` 的 `nixpaks` 集合注册，`home/linux/gui/base/browsers.nix` 的
   `home.packages` 加入 Firefox；Linux Chrome 已在该文件中安装。macOS 按需在
   `modules/darwin/apps.nix` 的 casks 加入 `firefox`/`google-chrome`。
3. 按需调整 `home/linux/gui/niri/conf/windowrules.kdl` 与 `home/darwin/aerospace/aerospace.toml`
   中对应窗口规则；Linux 已有 Chrome 和网页 App 规则，见 [工作协作应用](./work-apps.md)。
4. 从 `home/linux/gui/base/browsers.nix` 的 `home.packages` 移除 zen-browser 条目、删除
   `home/linux/gui/niri/conf/windowrules.kdl` 中的 `app-id="zen"` 规则
5. 直接 `just local` 部署；`nix flake lock --update-input zen-browser` 不需要

## 参考

- 上游仓库：<https://github.com/zen-browser/desktop>
- Nix flake：<https://github.com/youwen5/zen-browser-flake>
- 发布页：<https://github.com/zen-browser/desktop/releases>
