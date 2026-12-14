# 2026-12 配置审计

> 下表保留审计时的状态。主机装配、跨平台密钥清单、`just local`
> 模式分派，以及 NixPak 权限收紧与去重、`vars/networking.nix`
> 统一主机表、跨层去重与测试收口均已落地，当前入口见[主机共享配置与部署](./host-shared-modules.md)与[2026-12 变更记录](./changelog/2026-12.md#architecture-cleanup-2026-12-14)。Hermes 的运行时链接仍按 UID
> 1000 配置。

本文记录 2026-12-01 对本仓库的一次完整审计：架构、工具入口、死配置、文档与性能，以及据此执行和留待裁决的变更。目标是“统一入口、删掉不用的、补齐实时时间记录”。配置变更的索引见
[变更记录](./changelog/2026-12.md#2026-12-01)（2026-12-01 段）。

## 方法

- 静态引用链：每个 `.nix`、overlay、input 是否有消费者；文档描述是否与当前代码一致。
- 使用证据：本机 5 个月 shell 历史（nushell 1731 条、atuin
  1905 条，仅聚合，不输出原文）、运行进程、配置目录修改时间。CLI 工具“历史 0 次”是强信号；GUI 应用只作旁证。
- 删除原则：只删有证据且不改实际行为的项；有近期使用痕迹或无法在本机验证的，列入“待裁决”，不自动删除。不删除任何运行数据。

## 工具入口统一

| 类别       | 保留入口                                     | 本次移除                             | 证据                                                                   |
| ---------- | -------------------------------------------- | ------------------------------------ | ---------------------------------------------------------------------- |
| 编辑器     | Neovim（`EDITOR`、MIME 首选）                | Helix 配置目录与 MIME 关联           | `hx` 历史 0 次；Neovim 是 `EDITOR`/MIME 唯一入口                       |
| IDE        | VSCode、Zed、Delta                           | Cursor（`code-cursor`、窗口规则）    | Cursor 目录 5 个月未动，历史 0 次                                      |
| 笔记       | Obsidian                                     | Joplin CLI                           | Joplin 配置目录 5 个月未动，历史 0 次；Obsidian 两个 vault 近 4 天打开 |
| 终端       | Linux kitty；macOS Ghostty                   | 无（此前已统一）                     | `keybindings.kdl` 三个终端入口全部 kitty                               |
| 文件管理器 | Dux Files（`dfiles`）                        | Yazi（`yy` 包装与 shell 集成）       | `yy`/`yazi` 历史 0 次；`dfiles` 是 Mod+Shift+E 与目录 MIME 入口        |
| 终端复用   | Herdr、Tern                                  | Zellij（自动启动、`zj`、369 行配置） | kitty 被自动启动排除，而 kitty 是 Linux 唯一终端；`zj` 历史 0 次       |
| 浏览器     | Zen（默认）、Chrome（Notion/Linear web app） | 无                                   | 两者都在使用                                                           |
| 启动器     | Noctalia；fuzzel 仅供 TOTP 菜单              | 无                                   | —                                                                      |
| 时间记录   | tailctl（TUI + 采集器）                      | —                                    | 新增，见 [ActivityWatch 与 tailctl](./activitywatch-tailctl.md)        |

同时删除的失效 shell 条目：`oy`（指向未安装的 opencode）、`cy`（codex，2026-07 后未用，现入口是 omp）、`k = kubectl`（未安装）。被注释掉的 Claude 通道环境变量、未启用的 completion、两份 pip 配置和
`defaultEditor` 语句一并清理，保留解释性文字。

macOS 侧的 Joplin
cask 与 Joplin/Cursor 窗口规则按同一“统一入口”原则移除，但**本机没有 macOS 使用证据**，artemis 需要下次
`darwin-rebuild` 才生效。

## 已修正的失效状态

- `~/.config/systemd/user/hypridle.service.d/override.conf` 把 `ExecStart` 钉在旧 store 路径
  `hypridle-0.1.7`，被 GC 后会导致空闲守护下次登录无法启动。已删除该 drop-in，服务回到 Home
  Manager 单元（0.1.8），`~/.config/hypr/hypridle.conf` 与仓库文件逐字节一致。
- Noctalia 中键由未安装的 `pwvucontrol` 改为已安装的 `pavucontrol`。
- 文档事实漂移 7 处（identity 路径、Apollo 家目录不清空、Homebrew 镜像、Hestia
  OMP 安装来源、Zen 回滚步骤、主机状态/硬件标注、根 README 的 agenix 路径）已按当前配置修正。

## 已落地的架构修正

- 桌面能力抽成 `hosts/_shared/desktop.nix`（NixOS 与 Home
  Manager 两组模块列表），apollo、athena、generic 三个 output 只保留各自差异；启动超时只在
  `modules/nixos/base/core.nix` 以 `mkDefault 10` 声明一次，桌面模块不再覆盖。`nix eval`
  投影确认三台主机的 niri、nix-ld、keyring、greetd 自动登录与 Noctalia
  greeter 取值不变；Hestia 不导入该 base，不受影响。
- `documents/changelog.md` 拆成按月文件
  `documents/changelog/YYYY-MM.md`，根文件只保留最近标题、月份导航与写入规则，旧锚点链接全部迁移。
- CI（`.github/workflows/flake_evaltests.yml`）拆成两个 job：只读格式检查（`checks.x86_64-linux.pre-commit-check`，nixfmt
  `--check`、typos、prettier `--check`）与 `nix eval .#evalTests` 断言；Darwin 新增
  `outputs/aarch64-darwin/tests/policy`，断言 SSH 保留密码登录、隔离 Apollo 专用 sudo 密文与软链、不安装 Joplin/Cursor
  cask。修正了 git-hooks 的 prettier 在只读模式下同时传 `--check` 与 `--list-different`
  的冲突，并补了 `ratatui` 的 typos 白名单。
- `modules/darwin/security.nix`
  保留密码登录策略，只修正误导性的命名与注释；Linux 桌面的密码登录与防火墙策略保持不变。
- 新增 `vars/theme.nix`（经 `myvars.theme` 读取）作为主题与字体的唯一来源（Catppuccin
  mocha/pink、Maple Mono NF CN
  13pt），GTK、Kvantum、kitty、Ghostty、系统 monospace、kmscon、Neovim、Noctalia 从它派生。Neovim 经
  `~/.config/nvim-theme.lua` 读取，文件缺失时回退内置默认值；Noctalia 由生成的 `00-fonts.toml`
  提供基础字族，主 `config.toml` 与状态目录 `settings.toml` 仍可覆盖。Niri 的 live
  KDL 蓝橙配色与 wemeet 独立二进制主题不并入。
- 删除 `nerd-fonts.fira-code`、`iosevka` 与
  `hyprpicker`。GTK 的 Noto 字体、图标字体与 CJK 后备经反向依赖核查仍在使用，保留。

## 架构与安全发现（仅记录，未改动）

| 严重度 | 发现                                                                                 | 位置                                                                                                | 建议                                                                         |
| ------ | ------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| 高     | Linux 桌面默认允许 SSH 密码认证、关闭防火墙；普通用户与 root 共用仓库内初始密码 hash | `modules/nixos/base/ssh.nix:4,12`、`vars/default.nix:10`、`modules/nixos/base/user-group.nix:38,57` | 本人决定保留现状；如需收紧，关闭密码登录、启用防火墙并把密码改走 secret 文件 |
| 中     | NixPak `common.nix` 直接开放摄像头，`common/gui-base` 重复挂载声明                   | `hardening/nixpaks/common.nix:230,216`、`gui-base.nix:40`                                           | 收敛到 Telegram 实际需要的权限                                               |
| 中     | `_shared/nvidia.nix` 混入 Sunshine 策略，preservation 混入 Noctalia 依赖             | `hosts/_shared/nvidia.nix:32`、`hosts/_shared/preservation.nix:303`                                 | 按能力归属拆分                                                               |
| 中     | secrets 三平台各自维护清单，HM 写死 UID 1000                                         | `secrets/home.nix:77`、`hosts/olympians-hermes/home.nix:35`                                         | 共享清单，消费者用 `config.age.secrets.*.path`                               |
| 中     | 主机地址散落在 SSH 文本、knownHosts、备份与 OMP 同步脚本                             | `vars/networking.nix:3,31,58`、`omp-sync.py:13`                                                     | 统一主机表                                                                   |
| 中     | `overlays/wemeet` 用正则改写上游 `preFixup`，主题锁死 3.26.10.401                    | `overlays/wemeet/default.nix:4-9`、`theme.json:2`                                                   | 升级即失败，建议改为上游已有配置项或固定版本                                 |
| 低     | `overlays/slack` 锁定 4.53.287 并修补剪贴板（当前锁定 nixpkgs 为 4.51.180）          | `overlays/slack/default.nix:10-13`                                                                  | 待上游升级至修复版本且剪贴板锁死解决后再评估删除                             |
| 低     | 29 个 just recipe 中 `local` 的 mode 只区分 debug，其他值全部 switch                 | `utils.nu:21,26`                                                                                    | 改名或严格枚举                                                               |

## 性能：TaiL v1 → tailctl

| 指标         | TaiL v1（Hyprland + egui）               | tailctl v2                                   |
| ------------ | ---------------------------------------- | -------------------------------------------- |
| 常驻图形界面 | egui 窗口 + 36 MB 字体资源               | 无；看板按需打开                             |
| 采集方式     | Hyprland IPC + 1 s 轮询更新、空 AFK 循环 | niri 事件流 + Wayland 空闲通知，无轮询       |
| 采集器 RSS   | 未测（v1 无法在 niri 运行）              | 约 5 MB                                      |
| 存储         | 自有 SQLite + r2d2 连接池                | aw-server-rust（约 13 MB RSS），兼容 AW 生态 |
| 二进制       | 多 crate + tokio/egui/resvg              | 3.1 MB，无 tokio/reqwest/数据库              |

v1 的 AFK 任务只有空循环，窗口切换时又先重置活动时间再判断 AFK，离开电脑的时间可能被记为使用时间；v2 以 Wayland 空闲通知为准并回溯阈值。

## 待裁决（有近期使用痕迹或本机无法验证，未改动）

- VSCode、Zed、Delta 三者都有近期使用痕迹，是否收敛到一个 IDE 由本人决定。
- `lazygit`、`curlie`、`httpie` 历史 0 次，但 agent 内部调用不在 shell 历史里；`hyprpicker` 已删除。
- macOS Alacritty 无任何绑定（Ghostty 是唯一入口），artemis 侧验证后可删。
- `preservation.nix`
  中 Cursor、Joplin 的数据目录映射未删：删除不等于删数据，但在 preservation 主机上等价于下次重启后不再保留，需本人确认数据已无用。
- `~/.local/share/type4me-linux`（1.2 GB 模型）、`~/.config/type4me-linux`、
  `~/.local/bin/type4me-linux` 与孤立的 `type4me-linux.service.d`
  是 Voiceless 替代前的残留；删除命令：`rm -rf ~/.local/share/type4me-linux ~/.config/type4me-linux ~/.local/bin/type4me-linux ~/.config/systemd/user/type4me-linux.service.d`。
- `wl-clipboard`、`btop`、`fzf`、`tealdeer`、`gdu`、`gnumake`、`neovim`
  在系统与 home 两层重复安装（同一 store 路径，无额外开销）；30 余条 `gc*`
  别名在未装 gcloud 的主机上为空操作。
- 调研类文档（workspace-highlight 两份、wechat-image-clipboard、linux-font-selection、linux-bluetooth）与退役说明（orca、croc、btrbk）可归档合并。

## 参考

- 使用证据与引用链由四个只读审计子任务产出：系统/主机/部署入口、home 与 overlays、文档一致性、ActivityWatch 可行性（[调研记录](./activitywatch-tailctl.md#参考)）。
- ActivityWatch 模块与包版本以 `flake.lock` 锁定的 nixpkgs `d5cc6833` 为准。
