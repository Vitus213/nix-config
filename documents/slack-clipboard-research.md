# Slack Wayland 剪贴板锁死与应用层补丁

调查日期：2026-12-01；Apollo，Slack 4.53.287 / Electron 45.2.3 / Chromium 156.0.8078.80，niri
26.04，Noctalia 5.5.0。

## 已证实的问题

Slack 可以在没有键盘焦点时由主进程写剪贴板。niri 使用的 Smithay
`ff5fa7df392cecfba049ffed55cdaa4e98a8e7ef` 在
[`data_device/device.rs:148-160`](https://github.com/Smithay/smithay/blob/ff5fa7df392cecfba049ffed55cdaa4e98a8e7ef/src/wayland/selection/data_device/device.rs#L148-L160)
明确忽略无焦点客户端的 `wl_data_device.set_selection`；该分支不检查 serial。

Chromium 却先创建 `source_` 并据此认定自己是剪贴板所有者，`HandleNewSelectionOffer`
在所有者状态下直接返回，粘贴继续读取自身缓存。没有被合成器接纳的 source 无法正常收到
`cancelled`，状态会一直停留。另一个上游复现是在根本没有输入 serial 时不发送
`set_selection`，两者都导致同一种所有权假象。

本机自动复现：

1. 在独立 profile 启动原版 Slack，以 CDP 调用其真实桥接接口
   `window.desktop.clipboard.writeString('CDP-A-…')`，同时让焦点停在其他应用。
2. 协议日志出现 Slack 的 `set_selection`，系统 `wl-paste` 仍为原内容。
3. 外部 `wl-copy` 写新文本，Slack 收到外部 selection，但粘贴没有发起
   `wl_data_offer.receive`，实际频道输入框粘出 `CDP-A-…`。

这证明了实际拒绝路径。此前把 niri 下的故障一律归因于“无 serial”，或认定补一行 `source_.reset()`
就能覆盖所有情况，均不准确。

## 版本与配置排查

| 对比                                        | 观察                                                                                                                                                                  | 边界                                                  |
| ------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------- |
| 系统 generation 90 → 91                     | Slack 4.51.180 → 4.53.287；相关 niri、Noctalia、portal、fcitx、Wayland 包没有变化                                                                                     | 同时存在 FlClash 等无关变化，闭包对比不能单独证明因果 |
| Chromium 150 → 156                          | `wayland_clipboard.cc`、`wayland_serial_tracker.cc`、`wayland_data_device.cc`、`clipboard_ozone.cc`、`wayland_keyboard.cc`、`clipboard_factory_ozone.cc` 对比内容一致 | 只覆盖列出的源文件                                    |
| Slack 图片 IPC                              | 4.51.180 用同步 `writeImage`；4.53.287 用 `await clipboard.write([ClipboardItem])`                                                                                    | 可能影响触发时序，不能据此认定唯一回归点              |
| 降到 4.51.180                               | 用户反馈仍不能正常使用                                                                                                                                                | 降级不能解决本机问题                                  |
| 强制 X11                                    | 用户反馈仍不能正常使用                                                                                                                                                | 已撤销 wrapper；X11 桥接是另一条路径                  |
| 更换剪贴板管理器、Flatpak、手动 Ctrl+C 解锁 | 没有证明可解决本机故障                                                                                                                                                | 不作为修复方案，不把 Flatpak 等同于 clipboard portal  |

## 当前补丁

Wayland 下主进程的显式文本和图片写入改为启动固定 Nix store 路径的 `wl-copy`：

- 文本：`text/plain;charset=utf-8`；覆盖主进程文本 IPC、Copy Link/Email、Copy Image URL、Copy
  Installation ID。
- 图片：通过 Electron `nativeImage` 规范化为 PNG，再以 `image/png` 写入；覆盖
  `WRITE_IMAGE_TO_CLIPBOARD`。
- 子进程通过 stdin 接收原始字节；启动、stdin 或退出错误会拒绝 Promise；等待 `exit`
  而非后台 owner 仍可能持有的管道关闭。
- `wl-copy` 在本机使用
  `ext_data_control_v1`，不依赖输入 serial 或窗口焦点；这些写入不再创建 Chromium 的缓存所有权。
- preload 在 `desktop` 桥暴露后同步覆盖默认世界的
  `navigator.clipboard.write`/`writeText`，转交同一桥接；显式 `--ozone-platform=x11` 不安装覆盖。
- 构建脚本校验精确版本、入口、main/preload bundle
  SHA256、Electron 绑定与替换次数，重写 ASAR 偏移及 SHA256 integrity；升级布局变化时直接构建失败。

### 从 Slack 复制图片到外部

消息附件右键菜单的 **Copy image** 走网页
`navigator.clipboard.write`，preload补丁将它转交主进程，再通过 `wl-copy`
写入 PNG。点击复制后需要等待异步图片准备和写入完成，再到支持图片的输入框按 Ctrl+V；立即粘贴可能仍得到旧内容。**Copy
link** 只复制链接，不等于复制图片。

同一张图片、同一克隆 profile 的对照中，4.51.180 约 3 秒写出 PNG；当前修补版多次约 4～7 秒写出 PNG，其中一次真实粘入 Zen 的本地测试页，解码尺寸为 3094×858。这些是本次样本，不是固定耗时保证；另有一次等待 40 秒未完成，尚不能将所有偶发失败归因于等待不足。

此前“`getType()` 只在原生 `write()`
消费后才兑现”的结论错误，较长等待已观测到该 Promise正常兑现；已移除未部署的 `ClipboardItem`
构造函数拦截。保留原 `ClipboardItem` 和正常的 `await item.getType(type)`，不额外改变构造语义。

## 验证

对可写副本与正式安装包，在真实 Slack、独立 profile 和现有 niri 会话中完成（无 CDP 脚本注入）：

- 焦点在其他应用时，通过真实 Slack 桥接复制文本，`wl-paste` 读取到相同文本。
- 随后外部复制新文本，真实 Ctrl+V 在 Slack 频道与 Thread 输入框粘出新文本。
- 无焦点时通过真实桥接复制 PNG，系统提供 `image/png`，解码后 16×16 尺寸及全部 RGBA 像素符合输入。
- 图片复制后外部复制新文本，Slack 频道与 Thread 输入框粘出新文本。
- 消息真实右键 Copy image → 系统 `image/png`
  → 外部 Zen 浏览器真实 Ctrl+V，成功显示 3094×858 图片；随后外部复制
  `EXTERNAL-TEXT-AFTER-SLACK-IMAGE`，Thread 真实 Ctrl+V 正确粘入，测试后清空草稿。

测试只编辑并清空草稿，不发送消息。截图用
`grim`，不使用会覆盖剪贴板的 niri 截图动作。包构建与正式部署状态见[当月变更记录](./changelog/2026-12.md#slack-wayland-clipboard)。

## 回滚与维护

配置入口：`overlays/slack/{default.nix,patch-clipboard.py,wayland-clipboard.cjs,renderer-clipboard.js}`；安装与自启动入口：`home/linux/gui/base/work-apps.nix`。不需要修改用户 profile 或迁移安装方式。

如需回滚补丁，撤掉 overlay 的 `overrideAttrs`
补丁阶段并重新构建、切换、退出及重新启动 Slack。回滚会恢复原始剪贴板故障。即使 nixpkgs 更新到 4.53.287，也不能仅因版本相同而删除本 overlay；需先验证上游已修复相同复现路径。

## 来源

- [electron/electron#54645](https://github.com/electron/electron/issues/54645)：上游所有权缓存锁死报告及无输入 serial 的复现，调查时为 OPEN。
- [Chromium 156 wayland_clipboard.cc](https://github.com/chromium/chromium/blob/156.0.8078.80/ui/ozone/platform/wayland/host/wayland_clipboard.cc)：`FinishWrite`、`IsSelectionOwner`、`HandleNewSelectionOffer`。
- [Chromium clipboard_ozone.cc](https://github.com/chromium/chromium/blob/156.0.8078.80/ui/base/clipboard/clipboard_ozone.cc)：所有者的读缓存路径。
- [niri v26.04 Cargo.lock](https://github.com/YaLTeR/niri/blob/v26.04/Cargo.lock)：Smithay 的实际固定提交。
- [Smithay data_device/device.rs](https://github.com/Smithay/smithay/blob/ff5fa7df392cecfba049ffed55cdaa4e98a8e7ef/src/wayland/selection/data_device/device.rs)：无焦点写入被丢弃。
- [wl-clipboard](https://github.com/bugaevc/wl-clipboard)：data-control 写入与 MIME 支持。
