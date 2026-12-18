# Fcitx5 与 Rime 小鹤双拼

本文记录 NixOS（Fcitx5 + Rime）与 macOS（Squirrel +
Rime）当前输入法前端的外观、交互、配置入口、自动部署、验证与回滚方式。

## 当前方案

### 输入法结构与切换策略

日常输入只使用 Fcitx5 的 `rime` 输入法，不再在 Fcitx5 层面轮转英文键盘 `en`。`profile` 仅保留单个
`Default` 组与 `rime` 项（已移除未用的 `Intl` 组）。

- `Ctrl+Space`：Rime 内部切换小鹤双拼的 `中` / `Ａ`（`ascii_mode`）。
- `Ctrl+Alt+Space`：Fcitx5 救援激活/关闭键。
- `Shift`：不参与输入法切换。
- `CapsLock`：保持系统原生大写锁定功能，不参与输入法切换。
- `;`（分号）：候选窗打开时快速选择第 2 候选；单引号 `'` 保持为手动分词键。

Fcitx5 与 Rime 按应用独立维护输入状态：

- 全局 `config` 设置 `ShareInputState=Program`，`rime.conf` 设置
  `InputState="Follow Global Configuration"`。
- `fcitx5.custom.yaml` 通过 `app_options`
  将常用终端与代码编辑器（`kitty`、`code`、`Code`、`dev.zed.Zed`、`dev.zed.Delta`）设为默认英文（`ascii_mode: true`），在开发窗口与中文聊天/浏览窗口间切换时无需反复手切。
- `PreeditEnabledByDefault=True` 与 `rime.conf` 的
  `PreeditMode="Composing text"`、`PreeditCursorPositionAtBeginning=True`
  协同工作：行内直接显示双拼编码并将候选窗锚定在预编辑开头避免抖动，同时保障
  `voiceless-fcitx5-bridge`
  的语音听写行内预编辑正常显示（详见[Linux 语音输入](./linux-voice-input.md)）。
- `rime.conf` 设 `SwitchInputMethodBehavior="Commit raw input"`，避免意外切换时提交半成品汉字。

### 精简降噪与插件裁剪

- 仅安装当前使用的 Rime、GTK 集成与 Fcitx5 配置工具，不安装 Mozc/Hangul addon。
- `config` 在 `[Behavior/DisabledAddons]`
  中禁用 6 个与桌面/Rime 能力重叠或抢占快捷键的内置插件：`clipboard`、`quickphrase`、`unicode`、`kimpanel`、`spell`、`emoji`；保留
  `voiceless-bridge`、`classicui`、`rime`、`wayland`、`waylandim`、`ibusfrontend`、`xcb`、`xim`、`dbus`、`dbusfrontend`、`notifications`、`notificationitem`。
- 状态弹窗最小化：`ShowInputMethodInformation=True`、`CompactInputMethodInformation=True`、`ShowFirstInputMethodInformation=False`、`showInputMethodInformationWhenFocusIn=False`。
- `notifications.conf` 隐藏
  `wayland-diagnose-gnome`、`wayland-diagnose-kde`、`wayland-diagnose-other` 和 `fcitx-rime-sync`
  弹窗，保留 `fcitx-rime-deploy` 以便感知部署异常。

### Rime 小鹤双拼定制

Rime 数据使用 Nixpkgs 的 `pkgs.rime-ice`（overlay 仅覆盖 `fcitx5-rime.rimeDataPkgs`，不改全局
`rime-data`）。三份用户补丁分工如下：

- `default.custom.yaml`：通过 `__include: rime_ice_suggestion:/` 继承上游建议配置，只启用
  `double_pinyin_flypy`，候选数为 `menu/page_size: 7`，禁用 Shift/CapsLock/Ctrl 切中英，绑定
  `Ctrl+Space` 切 `ascii_mode` 与 `;` 选第 2 项。
- `double_pinyin_flypy.custom.yaml`：清空
  `translator/preedit_format: []`（行内保留紧凑 2 键双拼码，不展开为全拼），启用
  `translator/max_sentences: 3`（librime 1.17.0 长句增强），并通过 `switches/@3/reset: 0`
  默认关闭 Emoji 候选。
- `fcitx5.custom.yaml`：按 `Fcitx5 DebugInfo` 的程序名声明 `app_options`。

## 为什么不用 Shift 切换

Fcitx5 和 Rime 都可能处理 Shift：

- Fcitx5 默认有临时切换输入法的 Shift 行为，容易在 Rime 之前把当前输入法切到 `en`。
- Rime 的 `ascii_composer/switch_key` 支持 Shift，但 Shift 本身也是大小写、选择和快捷键修饰键。
- 在当前桌面前端组合中，Shift 观察到的是按住时临时变化、松开后恢复，不适合作为稳定的中西文切换键。

因此当前配置禁用 Shift 参与中西文切换，只保留 `Ctrl+Space` 作为稳定入口。

## 候选窗外观与跨端对齐

### Linux（Fcitx5 Classic UI `mocha-pink` v2）

Linux 桌面使用自建 `mocha-pink` v2 主题（Catppuccin Mocha 半透明底 + 磨砂柔粉胶囊高亮），以贴合 Niri
26.04 与 Noctalia 5.5.0 的通透极简风格：

- **材质与毛玻璃**：
  - 候选窗背景 `input-panel.svg`（48×48 画布）采用半透明 Mocha
    Base（`#1e1e2e`，`fill-opacity="0.86"`；菜单 `panel.svg` 为
    `0.92`）配极细内描边（`#cdd6f4`，`stroke-opacity="0.12"`），`theme.conf` 开启 `EnableBlur=True`
    并配合内缩 1px 的圆角蒙版
    `BlurMask=blur-mask.svg`（`rx="9"`，`BlurMargin=0`、`ShadowMargin=0`，避免
    `zwp_input_popup_surface_v2` 锚点偏移）。
  - 选中高亮 `highlight.svg`（32×32 画布）采用半透明磨砂柔粉胶囊（`fill="#f5c2e7"`
    `fill-opacity="0.18"` + `stroke="#f5c2e7"` `stroke-opacity="0.34"`
    `stroke-width="1"`），选中文字为亮柔粉 `#f5c2e7`（`[InputPanel]` 与 `[Menu]` 的
    `HighlightCandidateColor` 均设为 `#f5c2e7`，避免半透明底上对比度不足）。
- **四边等距几何与同心圆角**：Fcitx5 ClassicUI 横排布局中，`Highlight/Margin`
  同时作为 9-patch 切片边界与相对文字盒的外扩绘制距离，因此高亮胶囊到外框四边的实际留白满足
  `ContentMargin + TextMargin - Highlight/Margin`。当前参数设为
  `Background/Margin=12/12/12/12`、`ContentMargin=3/3/5/5`、`TextMargin=9/9/5/5`、`Highlight/Margin=8/8/6/6`，四边留白严格等于
  `4px`（左右文字距外框严格 `12px`），外圆角 `10px`（`rx="9.5"` + `1px` 描边）与高亮外圆角
  `6px`（`rx="5.5"` + `1px` 描边）精确满足同心圆角（`10 - 4 = 6`）。
- **序号与注释层级**：在 Fcitx5 5.1 中，4 个可选颜色键类型为
  `Optional|Color`，必须写成独立 INI 子节并附 `Value=#...` 才会生效（平铺在 `[InputPanel]`
  下会静默失效）：
  - `[InputPanel/CandidateLabelColor]`：`Value=#7f849c`
  - `[InputPanel/HighlightCandidateLabelColor]`：`Value=#b993b3`
  - `[InputPanel/CandidateCommentColor]`：`Value=#9399b2`
  - `[InputPanel/HighlightCandidateCommentColor]`：`Value=#c6a0be`
  - 搭配 `LabelTextSizeFactor=72`、`CommentTextSizeFactor=70` 与
    `ScaleWithDPI=True`，弱化辅助信息，突出候选词。
- **极简横排与字体**：横排 7 项且移除 `[InputPanel/PrevPage]` / `[InputPanel/NextPage]`
  翻页箭头（仍支持 `-`/`=` 与滚轮翻页）。`classicui.conf` 设置
  `Font="LXGW WenKai Screen 13"`、`MenuFont="Sans 11"`、`TrayFont="Sans Bold 10"`、`UseInputMethodLanguageToDisplayText=True`、`UseAccentColor=False`、`EnableFractionalScale=True`、`ForceWaylandDPI=0`。不声明
  `[AccentColorField]`，防止系统强调色覆盖 Mocha Pink 配色。

只改外观时，部署后可热重载 Classic UI（无需重建 Rime 词库）：

```bash
busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 ReloadAddonConfig s classicui
```

### macOS（Squirrel）

macOS 入口为 `home/darwin/rime-squirrel.nix`，与 Linux 共用 `pkgs.rime-ice`
数据及小鹤双拼补丁，并新增 `Library/Rime/squirrel.custom.yaml` 对齐 `mocha-pink` 视觉：

- 启用
  `translucency: true`、`inline_preedit: true`、`candidate_list_layout: linear`、`text_orientation: horizontal`，几何采用相同同心圆角（`corner_radius: 10`、`hilited_corner_radius: 6`、`border_height: 4`、`border_width: 4`），字体为
  `LXGW WenKai Screen`（`14 / 11 / 10`），候选格式 `candidate_format: "%c %@"`。
- `preset_color_schemes.mocha_pink` 声明 `color_space: srgb`，按 Squirrel 的 `0xBBGGRR` /
  `0xAABBGGRR` 字节序精确映射 Catppuccin Mocha
  Pink 半透明磨砂柔粉胶囊配色（`hilited_candidate_back_color: 0x33e7c2f5`、`hilited_candidate_text_color: 0xe7c2f5`、`hilited_candidate_label_color: 0xb393b9`、`hilited_comment_text_color: 0xbea0c6`）。
- `Library/Rime` 数据目录、`default.custom.yaml` 与 `squirrel.custom.yaml` 均不设置
  `force`，避免父目录强覆盖跳过碰撞检查。已有用户文件通过 Home Manager 的 `home-manager.backup`
  保护；若同名备份已存在，激活会停止，需手工整理后再部署。

## 配置入口

- `home/linux/gui/base/fcitx5/default.nix`：Home
  Manager 模块、文件托管、`home.activation.deployRime` 自动部署与 XWayland XIM 恢复服务。
- `home/linux/gui/base/fcitx5/config`：Fcitx5 全局快捷键、按应用共享状态、弹窗降噪与
  `DisabledAddons`。
- `home/linux/gui/base/fcitx5/profile`：Fcitx5 输入法组（仅 `Default` -> `rime`）。
- `home/linux/gui/base/fcitx5/classicui.conf`：Classic UI 主题、字体、横排与 Wayland 分数缩放配置。
- `home/linux/gui/base/fcitx5/rime.conf`：Fcitx5
  Rime 插件配置（预编辑模式、光标锚点、状态跟随与切出提交行为）。
- `home/linux/gui/base/fcitx5/notifications.conf`：隐藏的 Fcitx5 通知 ID 列表。
- `home/linux/gui/base/fcitx5/mocha-pink/`：`theme.conf`
  及 SVG 矢量素材（`input-panel.svg`、`blur-mask.svg`、`highlight.svg`、`panel.svg`、`radio.svg`、`next.svg`）。
- `home/linux/gui/base/fcitx5/default.custom.yaml`：Rime 全局补丁（7 候选、小鹤双拼、`Ctrl+Space` 与
  `;` 次选）。
- `home/linux/gui/base/fcitx5/double_pinyin_flypy.custom.yaml`：小鹤双拼方案补丁（行内不展开、`max_sentences: 3`、默认关 Emoji）。
- `home/linux/gui/base/fcitx5/fcitx5.custom.yaml`：按程序名配置默认英文 `app_options`。
- `home/darwin/rime-squirrel.nix`：macOS Squirrel 数据、双拼补丁与跨端 `squirrel.custom.yaml` 外观。
- `overlays/fcitx5/default.nix`：为 `fcitx5-rime` 注入 `pkgs.rime-ice`。

## 自动部署、重启与微信接入

### Rime 自动部署与同步权限闭环

Nix store 文件的 `mtime` 被归一化为 `1970-01-01`，且权限为 `0444`：若直接把 Rime `.custom.yaml`
软链进 `~/.local/share/fcitx5/rime/`，librime 既不会自动检测更新重建 `build/`，Rime
autosave 同步复制只读文件时还会在日志反复报 `error backing up file`。

当前 `default.nix` 通过
`home.activation.deployRime`（`entryAfter [ "writeBoundary" ]`）解决这两个根因：

1. 用 `install -m 0644` + 临时文件原子替换写入
   `default.custom.yaml`、`double_pinyin_flypy.custom.yaml`、`fcitx5.custom.yaml`（内容一致且已为可写普通文件时跳过，保留真实
   `mtime`）。
2. 为 `~/.local/share/fcitx5/rime/sync/` 补齐 `u+w` 写权限，消除历史只读文件导致的 autosave 报错。
3. 以 3 份 YAML 的 store 路径与 `${pkgs.fcitx5-rime}` 构成指纹写入
   `.hm-deploy-hash`；仅在指纹变更或缺少 `build/default.yaml` /
   `build/double_pinyin_flypy.schema.yaml` 时，调用 `rime_deployer --build`
   在临时目录构建成功后原子替换 `build/`（共享数据目录使用 `${pkgs.fcitx5-rime}/share/rime-data`）。
4. 若当前存在图形会话 D-Bus 且 `org.fcitx.Fcitx5` 在线，自动调用
   `ReloadConfig`、`ReloadAddonConfig s rime`、`ReloadAddonConfig s notifications`
   安全热重载，不中断 `voiceless-fcitx5-bridge`。

### 服务重启与手工重建

当前会话中的 Fcitx5 只由 Home Manager 的 `fcitx5-daemon.service` 启动，用户级
`org.fcitx.Fcitx5.desktop` 设 `Hidden=true` 禁止 XDG autostart 重复拉起。调整 `DisabledAddons`
或需要彻底重载插件与 `build/fcitx5.yaml` 时重启服务：

```bash
systemctl --user restart fcitx5-daemon.service
```

若需绕过激活脚本手工强制重建 Rime：

```bash
rm -rf ~/.local/share/fcitx5/rime/build
mkdir -p ~/.local/share/fcitx5/rime/build
rime_deployer --build \
  ~/.local/share/fcitx5/rime \
  "$(dirname "$(find /nix/store -path '*/share/rime-data/fcitx5.yaml' | head -1)")" \
  ~/.local/share/fcitx5/rime/build
```

### 微信接入

微信 `4.1.13.29` 使用原生 Wayland，应用局部设置
`QT_IM_MODULE=text-input-unstable-v3`。Fcitx5 与 Rime 小鹤双拼保持不变；XWayland 启动探测（`ExecStartPre=xprop -root`）和
`fcitx5-xim-recovery.timer`
继续为 Chrome/VSCode 等 X11/XWayland 应用保留，详见[Linux 微信、QQ 与飞书](./linux-im-apps.md)。

## 验证

检查 Fcitx5 服务、状态、XIM 与 `voiceless-fcitx5-bridge`：

```bash
systemctl --user is-active fcitx5-daemon.service
fcitx5-remote -n
fcitx5-remote -q
fcitx5-remote
busctl --user call org.fcitx.Fcitx5 /voiceless dev.voiceless.Fcitx5Bridge1 Status
nix shell nixpkgs#xprop -c xprop -root XIM_SERVERS
```

期望 `fcitx5-remote` 依次输出 `rime`、`Default`、`2`，`XIM_SERVERS` 包含 `@server=fcitx`。

通过 D-Bus 核对生效配置（重点确认 4 个 `Optional|Color`
非空、`EnableBlur=True`、`ShareInputState=Program`、`DisabledAddons` 生效）：

```bash
busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 GetConfig s "fcitx://config/addon/classicui/theme/mocha-pink"
busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 GetConfig s "fcitx://config/addon/classicui"
busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 GetConfig s "fcitx://config/addon/rime"
busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 GetConfig s "fcitx://config/addon/notifications"
busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 GetConfig s "fcitx://config/global"
```

检查 Rime 可写托管文件、编译产物与日志洁净度：

```bash
stat -c '%a %F %n' ~/.local/share/fcitx5/rime/{default,double_pinyin_flypy,fcitx5}.custom.yaml
rg -n 'page_size|semicolon|Shift_R|Control\+space|ascii_mode' ~/.local/share/fcitx5/rime/build/default.yaml
rg -n 'max_sentences|preedit_format|emoji' ~/.local/share/fcitx5/rime/build/double_pinyin_flypy.schema.yaml
cat ~/.local/share/fcitx5/rime/build/fcitx5.yaml
journalctl --user -u fcitx5-daemon.service --since "5 minutes ago" --no-pager
```

期望 3 份 `.custom.yaml` 均为 `644 regular file`，`build/default.yaml` 含 `page_size: 7` 与
`semicolon` 次选，`build/double_pinyin_flypy.schema.yaml` 含 `max_sentences: 3`，日志无
`error backing up file`。

## 回滚

- **外观回滚**：将 `classicui.conf` 的 `Font` 调回 `"LXGW WenKai Screen 14"` 或
  `"Noto Sans CJK SC 14"`；若 Niri 下毛玻璃效果不符合预期，将 `mocha-pink/theme.conf` 的
  `EnableBlur` 改为 `False` 并把 `input-panel.svg` 的 `fill-opacity` 调回
  `1`。若要退回 Fcitx5 内置主题，删除 `Theme=mocha-pink` 行后部署并重载 Classic UI。
- **候选与交互回滚**：在 `default.custom.yaml` 将 `menu/page_size` 改回 `9` 或删去 `semicolon`
  绑定；在 `double_pinyin_flypy.custom.yaml` 删除 `translator/preedit_format: []` 或把
  `switches/@3/reset` 改回 `1`；在 `config` 将 `ShareInputState` 改回 `All` 或从
  `[Behavior/DisabledAddons]` 移出需要恢复的内置插件，部署后重启 `fcitx5-daemon.service`。
- **输入法组 / Shift 回滚**：在 `profile` 重新加入 `keyboard-us` 或 `Intl` 组；在
  `default.custom.yaml` 调整 `ascii_composer/switch_key/Shift_L` / `Shift_R`。Home Manager 切换时
  `home.activation.deployRime` 会自动重编 Rime。
