# Linux 桌面基础配置

这个目录存放 Linux 图形桌面的通用 Home Manager 模块。

## 模块分类

| 文件或目录          | 用途                                                                    |
| ------------------- | ----------------------------------------------------------------------- |
| `noctalia/`         | Noctalia Shell 配置和用户服务                                           |
| `hypridle/`         | 空闲管理                                                                |
| `fcitx5/`           | Fcitx5 输入法                                                           |
| `gtk.nix`           | GTK 主题                                                                |
| `xdg/`              | XDG 文件关联和 autostart                                                |
| `browsers.nix`      | 浏览器                                                                  |
| `desktop-tools.nix` | 日常桌面工具                                                            |
| `dev-tools.nix`     | GUI 开发工具                                                            |
| `editors.nix`       | GUI 编辑器                                                              |
| `zed-settings.json` | Zed `settings.json`，由 `home/base/gui/zed.nix` 链接到 `~/.config/zed/` |
| `media.nix`         | 媒体应用                                                                |
| `voice-input.nix`   | Voiceless 语音输入与 overlay 服务                                       |
| `creative.nix`      | 创作软件                                                                |
| `note-taking.nix`   | 笔记应用                                                                |
| `timetrack.nix`     | tailctl 时间采集与 ActivityWatch                                        |
| `misc.nix`          | 电子书、远程桌面、Orca 与即时通信应用                                   |
| `nvidia.nix`        | NVIDIA 相关用户级配置                                                   |

## Noctalia Shell

声明配置固定原生 Noctalia `5.5.0`，由 `noctalia.service` 用户服务启动。软件包入口是
`pkgs.noctalia`，配置与本地插件位于 `noctalia/`。apollo 已完成挂载顺序修正版的
`switch`，运行系统与开机 profile 一致；主要桌面检查和真实错误/正确密码解锁均已通过。迁移与完整回滚见
[Noctalia v5](../../../../documents/noctalia-v5.md)。

`noctalia/config/config.toml` 是仓库基础层；Home Manager 按文件链接到
`~/.config/noctalia/`。GUI 改动保存在
`~/.local/state/noctalia/settings.toml`，最后加载并覆盖基础层。服务使用
`TERMINAL=kitty`，启动的应用由独立 systemd transient service 承载。

原生 Shell 提供状态栏、通知、启动器、剪贴板、锁屏、夜间色温和会话菜单。锁屏命令是
`noctalia msg session lock`；构建选项 `pam_service=noctalia-lock` 为正式 PAM
helper 选择专用栈，GNOME Keyring 继续由 greetd 登录阶段解锁。详见
[PAM 说明](../../../../documents/lockscreen-pam.md)；Apollo 的开机 Noctalia
Greeter 图形登录声明及部署边界见 [登录与钥匙环](../../../../documents/greetd-login-keyring.md)。

壁纸目录为 `/home/vitus/Pictures/Wallpapers`，Home Manager 链接到固定 wallpapers input 的 `jpg/`
子目录。当前基础壁纸为 `dome.jpg`，递归浏览开启，自动换图关闭，Shell 从壁纸生成配色。使用
`noctalia msg wallpaper-set <path>` 换图；更新图库需更新 wallpapers input 并部署。

本地 `vitus/desktop` 插件桥接现有 TOTP 脚本与系统负载；番茄钟使用固定社区插件
`thepunkoff/pomodoro`。TOTP 密钥仍由 agenix 提供，旧番茄钟统计仅保存在本机私有备份中。

TOTP 四个脚本仍由本地 Luau 插件调用，菜单使用 fuzzel，验证码依赖 oath-toolkit。命令生成失败会区分缺少 oathtool、无效密钥和其他错误，复制动作不会在生成失败时写入空值；剪贴板写入失败也不会提示“已复制”。菜单缺少程序返回 127，取消菜单保持正常退出。展示脚本仍用退出 0 的 error
JSON 报告预期配置/生成错误，供 Luau 显示具体原因。

## 桌面工具边界

`virt-viewer` 与 `udiskie` 仅在 GUI 层安装/启用，TUI 不再声明图形浏览器
`BROWSER=zen`。Noctalia 负责壁纸、会话菜单与媒体控制，不再安装 swaybg、wlogout、app2unit、qt6ct 或 playerctl/playerctld。保留桌面 wl-clipboard、亮度与网络编辑工具，以及 pavucontrol；音频终端混音器不再额外安装 pulsemixer，`hyprpicker`
已删除。

截图统一为 Niri/Noctalia 桌面入口，录屏统一为 OBS。OBS 仅保留 PipeWire 音频采集插件；高级插件移除不删除用户场景数据，已有依赖场景需按需重新加入插件，见
[屏幕共享与 OBS](../../../../documents/wayland-screen-sharing.md#obs)。

GTK 配置仅维护 GTK 3/4。当前 nixpkgs 已标记 GTK 2 为 broken，Home Manager 更新到已跳过 GTK
2 输入法缓存的上游修复，不开启全局 `allowBroken` 或自行回移缓存模块。

## 空闲策略

`hypridle` 当前按以下顺序处理空闲动作：

- 3 分钟：关闭键盘背光，恢复活动后还原键盘背光。
- 20 分钟：调用 Noctalia 锁屏。
- 20 分 30 秒：通过 `niri msg action power-off-monitors` 关闭显示器，恢复活动后重新打开显示器。

## 时间记录

`timetrack.nix` 导入 tailctl（TaiL v2）的 Home Manager 模块：用户服务 `tailctl.service` 随
`niri.service` 启停，订阅 niri 事件流与 Wayland 空闲通知，把窗口与 AFK 区间写入本机
`aw-server-rust`（127.0.0.1:5600）。`Mod+T` 打开 htop 风格终端看板，`tailctl status`
输出一次性摘要。AFK 阈值 180 秒与 hypridle 首个空闲动作对齐。细节、验证与回滚见
[ActivityWatch 与 tailctl 时间记录](../../../../documents/activitywatch-tailctl.md)。

## 参考

- <https://github.com/noctalia-dev/noctalia/tree/v5.5.0/docs/user>
- [上级目录说明](../README.md)
