# Linux 语音输入

本文记录 NixOS + Niri Wayland 桌面的语音输入方案。配置位于 Linux GUI Home
Manager 基础模块，也会进入使用该模块的同类桌面会话。

## 常驻识别与快捷键

Voiceless 是 Niri 唯一的全局语音输入入口，二进制不再由 Nix 构建。

- 安装方式：Bun 全局包 `bun add -g voiceless`（npm 上的 `voiceless` 主包加平台子包
  `voiceless-linux-x86_64-gnu`），入口在 `~/.cache/.bun/bin/voiceless`
- 更新方式：`voiceless update`，或 `bun add -g voiceless@latest`；都不经过 nix-config
- Home Manager 配置：`home/linux/gui/base/voice-input/`（`default.nix` 与浮层文件 `overlay/`）
- Niri 快捷键：`home/linux/gui/niri/conf/keybindings.kdl`
- 发布来源：voiceless 仓库的 `.github/workflows/native-release.yml` 在 `v*`
  标签上构建并发布标准 CPU 包

`flake.nix` 不再有 `voiceless`
输入。nix-config 只保留桌面集成：运行时工具（`wtype`、`wl-clipboard`、`xsel`、`xdotool`）和三个用户服务；`eww`
与 `python3` 由单元直接引用，不进 `PATH`（`python3` 放进 `home.packages`
会与 editors 的 Python 环境冲突）。非 NixOS 二进制靠系统已有的 nix-ld 加载（`modules/nixos/desktop/fhs.nix`）。

## 安装与更新

```bash
bun add -g voiceless # 首次安装
voiceless update # 查询 npm latest，让 Bun 安装确切版本
voiceless --version
```

标准 CPU 包没有 GGUF/CUDA 引擎：本地识别使用 Sherpa-ONNX 模型（例如
`qwen3-asr-0.6b-int8`、`sense-voice-int8`）。`qwen3-asr-1.7b-gguf` 需要 voiceless
flake 的 CUDA 构建，当前配置不再提供。

Niri 不提供按键松开动作，因此 ScrollLock 的按住说话由 daemon 处理，不在 Niri 重复绑定。快捷键配置位于
`home/linux/gui/niri/conf/keybindings.kdl`。

Home Manager 声明三个随 Wayland 会话启动的用户服务。单元只依赖 `~/.cache/.bun/bin/voiceless`
这个稳定路径，升级 voiceless 不需要重建系统：

- `voiceless.service`：`voiceless daemon --mode quick`，常驻 daemon，在 http://127.0.0.1:8790/
  提供网页控制台
- `voiceless-overlay-eww.service`：专用于浮层的 `eww daemon`
- `voiceless-overlay.service`：Python 脚本订阅 `voiceless ctl watch`，驱动屏幕底部的 pill

浮层文件是 voiceless 仓库 `contrib/eww-overlay` 的副本，位于
`home/linux/gui/base/voice-input/overlay/`，发布到 `~/.config/eww-voiceless`。设置
`[audio] overlay = false` 后，浮层关闭并忽略该会话的识别文本和结束事件。

Niri 的 `Mod+Shift+D` 执行 `voiceless ctl toggle`（`~/.cache/.bun/bin` 已在会话 `PATH`
中）。ScrollLock 按住说话由 daemon 直接读 evdev，需要 `input` 组。

Noctalia 在 `home/linux/gui/base/noctalia/config/config.toml` 的 `[osd.kinds]` 中设置
`lock_keys = false`，关闭 Caps Lock、Num Lock 和 Scroll Lock 的屏幕提示。Voiceless 仍从 evdev 读取
`KEY_SCROLLLOCK`；音量与键盘布局提示使用各自的开关。需要恢复锁键提示时设为 `true`，再执行
`noctalia msg config-reload`。

## 配置与模型

识别配置在 `~/.config/voiceless/config.toml`（含密钥时权限必须
`0600`，不由本仓库管理）。本地模型用 voiceless 的模型管理器安装，进入 `~/.local/share/voiceless`：

```bash
voiceless model install qwen3-asr-0.6b-int8
voiceless doctor
```

## 验证

```bash
systemctl --user is-active voiceless.service voiceless-overlay.service voiceless-overlay-eww.service
voiceless --version
voiceless doctor
voiceless ctl status
```

## 已知限制

- 标准包只有 CPU 推理，没有 GPU GGUF 引擎，也没有 Fcitx5 桥接模块；文本经 `wtype` 或剪贴板上屏。
- 发布的二进制要求 glibc 2.35 及以上；在 NixOS 上由 nix-ld 提供 FHS 装载器。
- `voiceless update` 依赖 npm 上的 `latest` 与 Bun；Nix 只负责桌面集成，不负责 voiceless 版本。

## 回滚

恢复 `voiceless` flake 输入与 voiceless 自带的 Home Manager 模块（见 Git 历史中 `voice-input.nix`
的旧版本）并 rebuild，即可回到 Nix 构建的 CUDA 版。

## 参考资料

- [Voiceless](https://github.com/Vitus213/voiceless)
- [Niri 键绑定](https://github.com/niri-wm/niri/wiki/Configuration:-Key-Bindings)

## 当前架构（2026-11-23 改为 Bun 安装后）

- **识别**：标准 CPU 包，本地后端使用 Sherpa-ONNX 模型；云端后端沿用
  `~/.config/voiceless/config.toml` 的配置。
- **常驻 daemon**：`voiceless.service`（`voiceless daemon`）保持引擎常驻；快捷键调用
  `voiceless ctl toggle|start|stop|cancel`，或由 daemon 直接读 ScrollLock（`[hotkey] key`，需
  `input` 组且重新登录后生效；在此之前用 niri 的 `Mod+Shift+D`）。
- **上屏**：`wtype` 注入当前 Wayland 客户端，失败时回退剪贴板（`wl-copy`、`xsel`）。
- **浮层**：`voiceless-overlay-eww.service` + `voiceless-overlay.service`，配置在
  `~/.config/eww-voiceless`。
- **文本清理**：`[text]` 去掉“呃”等语气词，热词按拼音纠错并同时用于识别偏置。
- **控制台**：浏览器打开 http://127.0.0.1:8790/（由
  daemon 提供）：实时状态、引擎与模型、词库、模式与提示词、快捷键、历史与诊断。
- 排查：`voiceless doctor`、`voiceless ctl status`、`voiceless ctl watch`、`journalctl --user -u voiceless`。
