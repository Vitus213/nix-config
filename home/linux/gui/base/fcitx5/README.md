# Fcitx5 输入法

这个目录存放 Linux 桌面使用的 Fcitx5 与 Rime 小鹤双拼用户配置。

## 当前文件

- `default.nix`: 管理 Home Manager Fcitx5 服务、禁用系统 XDG autostart、`home.activation.deployRime`
  自动部署 Rime 补丁与修复 `sync/` 权限，以及 XWayland 重启后的 XIM 恢复服务
- `config`: 链接到
  `~/.config/fcitx5/config`，固定全局快捷键、按应用独立状态（`ShareInputState=Program`）、弹窗降噪与
  `DisabledAddons`
- `profile`: 链接到 `~/.config/fcitx5/profile`，仅保留 `Default` 组与 `rime`
- `classicui.conf` 和 `mocha-pink/`: 管理 `mocha-pink`
  v2 极简横排候选窗（霞鹜文楷屏幕阅读版 13pt、半透明毛玻璃、四边 `4px` 等距与 `10/6`
  同心圆角、半透明磨砂柔粉胶囊高亮、独立子节弱化序号/注释、无翻页箭头）
- `rime.conf`: 链接到
  `~/.config/fcitx5/conf/rime.conf`，管理行内预编辑、锚点固定、状态跟随与切出行为
- `notifications.conf`: 链接到
  `~/.config/fcitx5/conf/notifications.conf`，隐藏 Wayland 诊断与常规 Rime sync 通知，保留部署通知
- `default.custom.yaml`: Rime 全局补丁（`rime_ice_suggestion:/`、仅小鹤双拼、7 候选、`Ctrl+Space`
  切中英、`;` 次选）
- `double_pinyin_flypy.custom.yaml`: 小鹤双拼方案补丁（行内不展开、`max_sentences: 3`、默认关闭 Emoji 候选）
- `fcitx5.custom.yaml`: 按程序名设置默认英文 `app_options`（`kitty`、`code`/`Code`、Zed、Delta）

## 注意

仅安装 Rime 与所需前端集成；`config` 在 `[Behavior/DisabledAddons]` 中禁用
`clipboard`、`quickphrase`、`unicode`、`kimpanel`、`spell`、`emoji`，同时保留 `voiceless-bridge`
与 Wayland/X11 前端。

Rime 数据使用 Nixpkgs 的 `pkgs.rime-ice`。为避免 Nix store 只读链接导致
`mtime=1970`（librime 不自动重编）与 `sync/` 复制 `0444` 只读报错，三份 `.custom.yaml` 由
`home.activation.deployRime` 以 `0644` 原子写入 `~/.local/share/fcitx5/rime/`，按指纹变更自动调用
`rime_deployer --build` 重建 `build/` 并经 D-Bus 安全热重载。

`Ctrl+Space` 由 Rime 处理用于切换中/西文
`Ａ`；Shift、CapsLock 和 Control 不参与输入法切换；Fcitx5 全局仅保留 `Ctrl+Alt+Space`
作为救援快捷键。

Fcitx5 只由 Home Manager 的 `fcitx5-daemon.service` 启动，用户级 autostart 禁用系统包自带的
`org.fcitx.Fcitx5.desktop`。服务启动前用 `xprop -root`
触发 Niri 按需 XWayland，`fcitx5-xim-recovery.timer` 每 10 秒检查 `XIM_SERVERS`
自动恢复 X11/XWayland 应用的 XIM 服务。

详细使用、macOS Squirrel 跨端对齐、验证和回滚方式见 `documents/fcitx5-rime-input-method.md`。
