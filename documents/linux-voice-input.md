# Linux 语音输入

Linux Niri 桌面统一使用 Voiceless。Home Manager 导入 Voiceless 自带模块，安装 CUDA 版
`voiceless.packages.${system}.voiceless`，启用常驻 daemon 与 eww 浮层，并加入 Fcitx5 桥接。配置入口是
`home/linux/gui/base/voice-input.nix`；版本由 `flake.lock` 固定。

## 常驻识别与快捷键

当前记录的本地识别方案为 `[asr] streaming_backend = "local-offline"`，模型 `qwen3-asr-1.7b-gguf`
通过 transcribe.cpp/CUDA 在 GPU 上推理，约占 2.5 GB 显存。Silero
VAD 按停顿切句，当前句每 0.5 秒重算用于实时显示，松手后生成最终结果。引擎、模型与云端整理选项仍由仓库外的用户配置决定；本仓库不改写这些选择。

`voiceless.service`
启动时将模型加载进显存；控制命令只向 daemon 发指令，避免为每次识别重复加载模型。daemon 的
`[hotkey] key` 可直接读取 ScrollLock，需要用户属于 `input` 组并重新登录：

- 按住 ScrollLock 说话，或短按切换识别状态。
- Ctrl+ScrollLock 使用整理模式。
- Niri 的 `Mod+Shift+D` 调用 `voiceless ctl toggle`，作为不依赖 input 组的应急入口。

Niri 不提供按键松开动作，因此 ScrollLock 的按住说话由 daemon 处理，不在 Niri 重复绑定。快捷键配置位于
`home/linux/gui/niri/conf/keybindings.kdl`。

Noctalia 在 `home/linux/gui/base/noctalia/config/config.toml` 的 `[osd.kinds]` 中设置
`lock_keys = false`。v5.5.0 将 Caps Lock、Num Lock 和 Scroll
Lock 的屏幕提示共用这一开关。Voiceless 继续从 evdev 读取
`KEY_SCROLLLOCK`，音量和键盘布局提示各自使用独立开关。需要恢复锁键提示时设为 `true`，再执行
`noctalia msg config-reload`。
[Noctalia 锁键提示实现](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/src/shell/osd/lock_keys_osd.cpp)

`voiceless stream` 在 daemon 运行且使用本地后端时把会话交给 daemon，复用已加载的模型。带 `--config`
或 `--backend` 时独立运行；输出、Ctrl-C 取消和 `--no-inject` 继续适用。

## 上屏与浮层

`voice-input.nix` 用本机 Nixpkgs 编译 `voiceless-fcitx5-bridge`，保持 Fcitx5 C++
ABI 一致。桥接和 daemon 共用 `voiceless` 输入，当前均为 `0.2.1`。daemon 仍使用独立固定的
`nixpkgs-voiceless`，桥接使用主 nixpkgs 的 Fcitx5。桥接在 `org.fcitx.Fcitx5` 的 `/voiceless` 暴露
`dev.voiceless.Fcitx5Bridge1.CommitString`，把文本发给指定输入上下文的
`FocusedContext`、`CommitToContext`、 `PreeditToContext`，以及返回手动打字统计的 `GetTypingStats`。

`inject.prefer = "fcitx5"`
时，识别中的文本通过桥接显示为输入框预编辑，最终文本由 Fcitx5 提交。Wayland（含新版微信）与 XWayland 应用均走当前输入法通道；桥接失败时，由用户配置的
`clipboard_fallback = true` 控制剪贴板回退。

Voiceless 包的 wrapper 自带录音和注入工具，不在全局额外安装 wtype 或重复声明 wl-clipboard。桌面公共剪贴板仍由
`desktop-tools.nix`
安装 wl-clipboard；语音模块保留 xsel、xdotool，供微信等 XWayland 应用使用 X11 剪贴板回退。

浮层由导入的 Home Manager 模块管理，服务为 `voiceless-overlay-eww.service` 和
`voiceless-overlay.service`，配置在 `~/.config/eww-voiceless`。旧的手动克隆 `~/.config/eww`、Python
pump 和 `voiceless-web.service` 不再是当前部署前提。

## 顶栏小组件与面板

Noctalia 顶栏的 Voiceless 小组件位于 `tail` 和 `control-center`
之间，每 15 秒刷新今日字数。鼠标在麦克风上停留约 0.5 秒后显示彩色面板，提前移开不会弹出。左键直接打开 GPUI 详情窗口，已有窗口时切回该窗口。右键立即刷新顶栏。

悬浮面板不抢键盘焦点。环形图旁的七天趋势用绿色表示语音、蓝色表示手动输入。指针移入面板可以操作按钮，向下滚动可以查看引擎占比和最近记录。移出顶栏和面板约 320 毫秒后自动收起。

- 「开始听写」和「停止听写」根据守护进程状态切换。开始、停止和「重新粘贴」都会先关闭面板，让键盘焦点回到原窗口，再执行操作。重新粘贴使用守护进程最近一次完成的听写结果。
- 「暂停」和「恢复」切换能否开启新听写，进行中的听写可以正常停止。面板打开期间会更新听写状态，操作失败时 Noctalia 会显示守护进程返回的错误。
- 「控制台」从守护进程查询当前地址，再交给默认浏览器。控制台关闭时显示提示。「详情」打开本机 GPUI 窗口。
- 刷新按钮同时更新状态、统计和环形图。需要键盘操作时用
  `noctalia msg panel-open vitus/desktop:voiceless-panel` 打开同一面板，按 `R` 刷新、`Enter`
  打开详情、`Esc` 关闭。

两个插件脚本优先使用 `~/.local/bin/voiceless-ui`，也可以直接使用
`~/work/voiceless/voiceless-ui/target/release/voiceless-ui`。当前部署从 Voiceless 仓库的
`voiceless-ui/` 本地构建客户端。面板通过 `voiceless-ui --ctl` 调用
`status`、`start`、`stop`、`pause`、`resume` 和 `repaste`。统计和绘图继续使用 `--summary-json` 和
`--donut`。找不到客户端时，顶栏显示灰色麦克风，面板显示错误并停用听写按钮。

`plugins/desktop`、`config.toml` 都经 `mkOutOfStoreSymlink` 指向仓库文件。Noctalia 会热重载 `.luau`
文件。修改 `plugin.toml` 后依次执行
`noctalia msg plugins disable vitus/desktop`、`noctalia msg plugins enable vitus/desktop`；修改顶栏布局后执行
`noctalia msg config-reload`。两者都不需要切换代际。

## 手动打字统计

桥接用 `GetTypingStats` 按本地日期统计输入。逐键输入包括输入法上屏的字符数 `ime_chars`
和直接输出的可打印字符数 `direct_chars`，`commits`
记录上屏次数。Fcitx5 剪贴板历史、QuickPhrase 和 Unicode 临时模式产生的文本单独记入
`paste_chars`，不计入手动字数和语音占比。应用自行处理的 `Ctrl+V`
不经过 Fcitx5，无法统计。Voiceless 经桥接提交的文本和密码输入框也不计入。文件只保存计数，数据写入
`~/.local/share/voiceless/typing_stats.json`，原子写入、权限
`0600`、保留 90 天。计数在输入法进程内累加，每 10 秒或有查询时落盘，输入法重启后从文件恢复。

查询与核对：

```bash
busctl --user call org.fcitx.Fcitx5 /voiceless dev.voiceless.Fcitx5Bridge1 GetTypingStats
voiceless-ui --summary-json
```

顶栏面板和 GPUI 总览显示语音与手动字数、语音占比，以及输入法上屏和直出的数量。当
`voiceless-ui --summary-json` 中的 `paste_today_chars`
大于零时，顶栏面板在手动输入下方单列当天的粘贴字数。旧版本缺少该字段时隐藏这一行。

## 用户配置、模型与控制台

`~/.config/voiceless/config.toml`
含云端密钥等用户选择，不由本仓库管理；模型与历史位于用户的数据目录，不写入 Git 或 Nix
store。本轮依赖清理不读取或删除这些文件。

浏览器打开
<http://127.0.0.1:8790/>，由常驻 daemon 提供控制台，可查看识别状态、控制开始/停止、管理引擎与模型、词库、模式和提示词、测试快捷键与上屏、查看历史及诊断结果。
`[text]` 可清理语气词，热词支持拼音纠错与识别偏置。

使用本地识别前，在控制台或 Voiceless 模型管理器安装当前选择的模型。切换云端识别或文本整理时，在用户配置中提供相应服务设置；CUDA 包的声明不代表所有会话都必须使用本地后端。

## 验证

配置变更后可检查：

```bash
niri validate
nix eval .#nixosConfigurations.apollo.config.home-manager.users.vitus.programs.voiceless.enable
nix eval .#nixosConfigurations.apollo.config.home-manager.users.vitus.programs.voiceless.package.pname --raw
```

在已部署的桌面会话中检查服务、模型与桥接：

```bash
systemctl --user is-active voiceless.service voiceless-overlay-eww.service voiceless-overlay.service
voiceless doctor
voiceless ctl status
busctl --user call org.fcitx.Fcitx5 /voiceless dev.voiceless.Fcitx5Bridge1 Status
busctl --user call org.fcitx.Fcitx5 /voiceless dev.voiceless.Fcitx5Bridge1 GetTypingStats
journalctl --user -u voiceless
```

实际验收应覆盖 ScrollLock 与应急快捷键、中文实时预编辑和最终提交、Wayland 与 XWayland 输入框、桥接不可用时的剪贴板回退，以及 daemon 常驻后显存不会为每次识别重复增长。这些是建议的验收场景，不表示本轮清理已运行或通过。

用键盘在任意输入框打字后，`GetTypingStats` 返回的 `ime_chars` 或 `direct_chars` 应随之增加。

## 调整与回滚

仅调整上屏方式时，在用户配置中把 `inject.prefer` 改为 `"clipboard"`。需要恢复全局 wtype 时，可在
`voice-input.nix`
显式加入该包；当前 wrapper 已提供的工具无需重复安装。修改应用来源或版本时更新 Voiceless input 与
`flake.lock`，重新部署，再检查上述服务与桥接。不要为回滚删除用户配置、模型或历史。

`nix flake update voiceless` 会同时更新桥接与 daemon 的源码。切换前用
`nix store diff-closures /run/current-system <toplevel路径>` 核对两者的变化。切换可能重启
`fcitx5-daemon.service` 和
`voiceless.service`，请先结束语音录入。回滚时一起恢复对应的锁文件和语音模块。

## 参考资料

- [Voiceless](https://github.com/Vitus213/voiceless)
- [Niri 键绑定](https://github.com/niri-wm/niri/wiki/Configuration:-Key-Bindings)
- [Fcitx5 与 Rime](./fcitx5-rime-input-method.md)
