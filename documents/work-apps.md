# 浏览器与工作协作应用

本文记录 Linux 桌面上的浏览器，以及 `apollo` 的 Slack、Notion、Linear。

## 浏览器

只装两个浏览器，配置在 `home/linux/gui/base/browsers.nix`，所有 Linux 桌面主机通用：

| 浏览器        | 来源                       | 用途                                                       |
| ------------- | -------------------------- | ---------------------------------------------------------- |
| Zen Browser   | flake input `zen-browser`  | 主浏览器，原生 Wayland，见 [Zen Browser](./zen-browser.md) |
| Google Chrome | 主 nixpkgs `google-chrome` | 第二浏览器；同时用来打开 Notion / Linear 网页 App          |

`modules.desktop.forceX11Compat` 开启时（apollo），Chrome 带 `--ozone-platform=x11`
启动，与 VSCode 一致，避免 4K 缩放下 Fcitx 候选框偏移。XWayland 剪贴板同步由
`overlays/xwayland-satellite`（上游 PR #431，双向优先使用 `ext-data-control-v1`）与
`overlays/niri`（`Smithay/smithay#2319`，拒绝无焦点 `set_selection` 时发送
`cancelled`）共同修复，解决原版 `xwayland-satellite 0.8.3`
在 X11 失焦写剪贴板后双向同步锁死（`#485`）以及 Chromium 无焦点写剪贴板后忽略外部粘贴（`niri#4885`）的问题。

## 工作协作应用（仅 apollo）

由 `modules.desktop.workApps.enable` 控制，配置在 `home/linux/gui/base/work-apps.nix`，在
`hosts/olympians-apollo/home.nix` 中开启。

| 应用   | 形式                       | 原因                                                |
| ------ | -------------------------- | --------------------------------------------------- |
| Slack  | nixpkgs 官方客户端 `slack` | 有官方 Linux 版                                     |
| Notion | Chrome `--app` 网页 App    | 官方只有 macOS / Windows 客户端                     |
| Linear | Chrome `--app` 网页 App    | 官方只有 macOS / Windows 客户端，Linux 不在路线图上 |

Slack 默认随登录自启动：模块把 `slack.desktop` 加入 `xdg.autostart.entries`（与
`home/linux/gui/base/xdg/autostart.nix` 的列表合并）。Notion / Linear 不自启动。

Slack 版本由 `overlays/slack` 固定到 4.53.287（Electron 45.2.3）。主 nixpkgs 已提供
[4.53.292](https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/pkgs/by-name/sl/slack/sources.nix)，但本地剪贴板补丁仍针对 4.53.287。旧版 4.51.180（Electron
43.1.1）的主窗口 240 秒内没加载出来时，Slack 会用这个从未显示的窗口弹出加载超时对话框；隐藏窗口没有
`xdg_toplevel` 角色，Chromium 导出它时 niri 返回
`exported surface had an invalid role`，整个进程 SIGTRAP。修复见 Chromium 576731833，Electron
45.2.2 起包含。本机的触发条件曾是 greetd 自动登录不经过 PAM 认证，登录 keyring 没有密码可解锁，Slack 启动时卡在 Secret
Service 密码框上，主窗口一直不显示，两次崩溃都发生在登录后 4 分钟。Apollo 当前声明关闭自动登录，开机先显示 Noctalia
Greeter 1.7.3 的全屏壁纸、时钟和密码输入界面，认证并解锁 keyring 后才进入 niri 及启动 Slack，见
[登录与钥匙环](./greetd-login-keyring.md)。先解锁 keyring 可消除这一已知等待触发条件。升级前仍需验证剪贴板补丁。

`overlays/slack` 同时修补
`app.asar`：niri 只接受持有键盘焦点的客户端设置剪贴板，Chromium 却在请求被丢弃后仍认定自己是所有者，之后不再读取任何外部复制；Slack 主进程的显式复制（Copy
link、Copy image
URL、`WRITE_STRING_TO_CLIPBOARD`、`WRITE_IMAGE_TO_CLIPBOARD`）因此在无焦点时写入就会锁死。构建期由
`overlays/slack/patch-clipboard.py` 把这些写入改走
`wl-copy`（`ext_data_control_v1`，不需要焦点），Chromium 不再成为 selection
owner。preload 同时将网页 `navigator.clipboard.write`/`writeText`
接到上述桥接，覆盖消息右键菜单的 Copy image。点击 **Copy image**
后等待图片写入完成，再去外部支持图片的输入框 Ctrl+V；本机样本约 4～7 秒，但耗时不固定。**Copy link**
只复制链接。原生 WebContents 的 Copy/Cut、`copyImageAt` 不在这些替换点内；机制、复现与验证见
[Slack 剪贴板锁死调研](./slack-clipboard-research.md)。升级 Slack 版本时必须同步核对补丁脚本的入口、Electron 绑定与替换次数断言，构建会在布局变化时失败而不是静默跳过。

Notion / Linear 的启动器由 Home Manager `xdg.desktopEntries` 生成 `notion.desktop` /
`linear.desktop`，可在应用启动器中搜索打开。

不使用 `notion-electron` 等第三方包装：它们由第三方维护，不比官方网页更可控。

网页 App 的启动命令形如：

```bash
google-chrome-stable --user-data-dir=~/.local/share/webapps/notion --class=notion --app=https://www.notion.so
```

- 独立 `--user-data-dir`：每个网页 App 是单独的 Chrome 进程，登录态互不影响，`--class` 才能生效。
- `--class`：设置窗口 app-id（`notion` / `linear`），供 niri 窗口规则匹配。

## 窗口分配

规则在 `home/linux/gui/niri/conf/windowrules.kdl`，工作区语义见
[Niri 工作区与窗口分配](./niri-workspaces.md)：

| 应用   | app-id                            | 工作区     |
| ------ | --------------------------------- | ---------- |
| Chrome | `google-chrome` / `Google-chrome` | `2browser` |
| Notion | `notion`                          | `5docs`    |
| Linear | `linear`                          | `5docs`    |
| Slack  | `slack` / `Slack`                 | `6chat`    |

## 持久化

apollo 当前使用普通 ext4 根分区，没有重启清空家目录的逻辑；以下目录通过
`hosts/_shared/preservation.nix` 映射到 `/persistent/home/vitus/`，保留登录态：

- `~/.config/google-chrome`：Chrome 主配置
- `~/.local/share/webapps`：Notion / Linear 网页 App 的独立配置
- `~/.config/Slack`

## 验证

```bash
nix eval .#nixosConfigurations.apollo.config.home-manager.users.vitus.xdg.desktopEntries.notion.exec
nix eval .#nixosConfigurations.apollo.pkgs.slack.version
```

部署后打开应用，用 `niri msg windows`
确认 app-id 与工作区。若 app-id 与规则不符（例如 XWayland 下大小写不同），按实际值调整
`windowrules.kdl`。

Slack 崩溃时看 `~/.config/Slack/logs/default/browser.log`：末尾是
`detectWebContentsLoadTimeOutEpic: timeout detected in WebContents Id: 1`
即为上述路径，同时 journal 里有
`libwayland: zxdg_exporter_v2 ... exported surface had an invalid role`。部署图形登录后，应确认输入登录密码即解锁 keyring，Slack 自启动时没有额外密码框；若仍出现，按
[登录与钥匙环](./greetd-login-keyring.md#验证与部署边界) 检查 greetd/PAM 日志与 login 集合的
`Locked` 状态，不能仅凭界面已进入桌面判断解锁成功。

## 待办

- Claude Desktop：官方 Linux Beta 只提供 `.deb` / apt 源，nixpkgs 尚无打包，需要基于官方 `.deb`
  自行打包后再加入；窗口规则 `title="^Claude"` → `4codex` 已存在。
