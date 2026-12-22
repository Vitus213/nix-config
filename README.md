<h2 align="center">Vitus213 的 NixCoffee</h2>

<p align="center">
  <img src="https://raw.githubusercontent.com/catppuccin/catppuccin/main/assets/palette/macchiato.png" width="400" />
</p>

<p align="center">
  <a href="https://github.com/Vitus213/nix-config/stargazers">
    <img alt="Stargazers" src="https://img.shields.io/github/stars/Vitus213/nix-config?style=for-the-badge&logo=starship&color=C9CBFF&logoColor=D9E0EE&labelColor=302D41">
  </a>
  <a href="https://nixos.org/">
    <img src="https://img.shields.io/badge/NixOS-26.11-informational.svg?style=for-the-badge&logo=nixos&color=F2CDCD&logoColor=D9E0EE&labelColor=302D41">
  </a>
  <a href="https://github.com/Vitus213/nix-config">
    <img src="https://img.shields.io/badge/NixCoffee-Vitus213-informational.svg?style=for-the-badge&logo=nixos&color=F2CDCD&logoColor=D9E0EE&labelColor=302D41">
  </a>
</p>

这个仓库是我的个人 Nix 配置，用来维护 NixOS、nix-darwin 和 home-manager 环境。它包含个人硬件配置、`/persistent`
持久化布局、private `mysecrets` input 和 agenix secrets，不适合作为通用模板直接套到陌生机器上。

**快速导航**：[主机清单](./hosts) · [密钥管理](./secrets) · [文档索引](./documents/README.md) ·
[变更记录](./documents/changelog.md) · [新机部署](./documents/fresh-nixos-preservation-deploy.md)

## 仓库架构

| 路径         | 作用                                                                                                                        |
| ------------ | --------------------------------------------------------------------------------------------------------------------------- |
| `flake.nix`  | flake inputs、二进制缓存配置；`outputs` 直接转交给 `outputs/`                                                               |
| `flake.lock` | 锁定 nixpkgs、home-manager、preservation、agenix、mysecrets 等输入                                                          |
| `outputs/`   | 按平台生成 `nixosConfigurations`、`darwinConfigurations`、eval tests 等输出                                                 |
| `lib/`       | `scanPaths` 扫描显式采用自动导入的模块目录                                                                                  |
| `hosts/`     | 每台机器的系统入口、硬件配置、网络、preservation 和主机专用模块                                                             |
| `modules/`   | 可复用的 NixOS / nix-darwin **系统级**模块                                                                                  |
| `home/`      | 可复用的 home-manager **用户级**配置，分 `base`（共享）/ `linux` / `darwin`                                                 |
| `secrets/`   | agenix 模块定义；密文本体来自 private `mysecrets` flake input                                                               |
| `vars/`      | 用户名、网络地址等跨模块变量（以 `myvars` 注入所有模块）                                                                    |
| `overlays/`  | 上游尚未覆盖的局部打包、补丁与命名适配                                                                                      |
| `hardening/` | Telegram 的 NixPak / bubblewrap 沙箱                                                                                        |
| `documents/` | **唯一的文档目录**：专题文档、排障记录、变更记录，入口是 [索引](./documents/README.md)                                      |
| `scripts/`   | 测试、部署与运维脚本（`test.sh`、`test-deploy.sh`、`deploy*.sh`、`activate-apollo.sh`、`sync-totp-from-vaultwarden.py` 等） |
| `Justfile`   | 常用命令入口，例如 `just local`、`just test`、`just local-host ...`                                                         |
| `AGENTS.md`  | 自动化代理（和人）在本仓库工作时的约定：验证方式、文档同步、changelog 规则                                                  |

### 一台主机是怎么拼出来的

`outputs/default.nix` 统一提供模块参数和系统内的 Home
Manager 设置。Linux 的四台 NixOS 主机和独立用户环境登记在
`outputs/x86_64-linux/default.nix`，Artemis 在
`outputs/aarch64-darwin/default.nix`。主机目录只放各自的硬件、服务和用户差异。详见
[输出与测试](./outputs/README.md)。

`modules/` 和 `home/` 下的聚合目录（如
`modules/nixos/desktop/`、`home/base/tui/`、`home/linux/gui/base/`）的 `default.nix` 使用
`mylib.scanPaths ./.`：**在这些目录里新增的 `.nix`
文件和子目录会被自动导入**，不需要手动登记；删除文件即取消导入。 `hosts/` 和 `outputs/`
则是显式列出导入。

### 想改某样东西，去哪里

| 想改的东西                          | 位置                                                                 |
| ----------------------------------- | -------------------------------------------------------------------- |
| 只影响某一台机器                    | `hosts/<host>/default.nix`（系统）或 `hosts/<host>/home.nix`（用户） |
| 所有 Linux 桌面的系统服务           | `modules/nixos/desktop/`                                             |
| 所有 NixOS 机器的基础设置           | `modules/nixos/base/`                                                |
| NixOS 和 macOS 共享的系统设置       | `modules/base/`                                                      |
| shell、git、编辑器等终端工具        | `home/base/core/`、`home/base/tui/`                                  |
| Niri、Noctalia、输入法等 Linux GUI  | `home/linux/gui/`                                                    |
| AeroSpace、Squirrel 等 macOS 用户层 | `home/darwin/`                                                       |
| 新增或修改一个 secret               | `secrets/*.nix` + private `mysecrets` 仓库，见 [secrets](./secrets)  |
| IP、网关、SSH 别名                  | `vars/networking.nix`                                                |
| 给某个包打补丁 / 换版本             | `overlays/<pkg>/`                                                    |

当前主要输出:

- NixOS 桌面: `apollo`、`athena`（兼家庭服务）、`generic`（模板）
- NixOS-WSL 终端: `hestia`
- macOS 桌面: `artemis`
- 独立 home-manager: `hermes`

`apollo` 是当前主力 NixOS 桌面，`athena` 是开发机兼家庭服务主机。`generic`
是不启用个人 secrets 和 preservation 的通用桌面模板。`hestia` 是 Windows
WSL 里的无桌面 NixOS。`artemis` 是 MacBook Pro M4 Pro（nix-darwin）。`hermes`
是 Ubuntu 上的独立 home-manager 配置。

当前关键输入和版本:

- 主 `nixpkgs`: `nixos-unstable`；macOS 使用 `nixpkgs-unstable`
- `home-manager`: `master`，跟随主 `nixpkgs`
- `preservation`: 管理 `/persistent` 持久化映射
- `agenix`: 管理 secrets 解密和 `/etc/agenix/*`
- `mysecrets`: private flake input，不在本仓库保存明文

更新频繁的 AI Agent CLI（omp、bb 等）不走 flake input，而是用户级 bun /
npm 全局安装，与系统更新解耦，见
[Nushell AI Agent 快捷命令](./documents/nushell-ai-agent-aliases.md)。

## 新 NixOS 机器最快流程

新机器不要一上来执行 `just local`。`apollo` 这类配置会把 `~/nix-config`、`~/.ssh`
等路径交给 preservation 管理；如果 `/persistent` 没准备好，或者 private
secrets 没 rekey，第一次切换后很容易看到 `nix-config` 目录变空、agenix 解密失败等问题。
`/etc/agenix/*` 仅链接到 `/run/agenix/*`，不再持久化解密后的文件；旧持久化副本保留。

最短成功路径:

1. 从 NixOS ISO 启动，分区、格式化并挂载 `/mnt`、`/mnt/boot`、`/mnt/persistent`。
2. 执行 `nixos-generate-config --root /mnt`，把当前机器的 `hardware-configuration.nix` 放进对应
   `hosts/olympians-<host>/`。
3. 如果新机器还不能访问 private `mysecrets`，首次安装先临时关闭 `modules.secrets.desktop.enable`。
4. 用 `nixos-install --root /mnt --flake .#<host>` 安装能启动的系统。
5. 重启前把 `/etc/machine-id` 和 SSH host keys 移到 `/mnt/persistent` 对应位置。
6. 第一次启动后生成 `/home/vitus/.ssh/id_ed25519`，把 public key 加入 private secrets
   recipients 并 rekey。
7. 确认 `~/nix-config/.git` 真实存在；如果 preservation 已经把 `~/nix-config`
   bind 到空目录，先把仓库内容复制进去。
8. 执行 `nix flake update mysecrets`，确认 `age.identityPaths` 指向
   `/persistent/home/vitus/.ssh/id_ed25519`。
9. 以上都满足后，再执行 `just local debug` 或 `sudo nixos-rebuild switch --flake .#<host>`。

完整命令和排障见
[全新 NixOS 机器部署本仓库并启用 preservation](./documents/fresh-nixos-preservation-deploy.md)。

## 组件

| 类别                       | 当前选择                                                                                                                                      |
| -------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| 窗口管理器                 | [Niri][Niri]                                                                                                                                  |
| 终端                       | Linux：[Kitty][Kitty]；macOS：[Ghostty][Ghostty]；另安装 Tern，按需使用 Herdr                                                                 |
| 状态栏、通知、启动器、锁屏 | [Noctalia][noctalia] `5.5.0`                                                                                                                  |
| 登录管理器                 | Apollo 声明使用 [Noctalia Greeter](./documents/greetd-login-keyring.md) + greetd（图形登录待部署验收）；其他桌面主机保留 [tuigreet][tuigreet] |
| 配色                       | [catppuccin-nix][catppuccin-nix]                                                                                                              |
| 网络管理                   | [NetworkManager][NetworkManager]                                                                                                              |
| 输入法                     | [Fcitx5][Fcitx5] + [Rime][rime] + [雾凇拼音 Rime Ice][rime-ice]                                                                               |
| 系统监控                   | [Btop][Btop]                                                                                                                                  |
| 文件管理                   | [Dux Files][dux-files]（`dfiles`）                                                                                                            |
| Shell                      | [Nushell][Nushell] + [Starship][Starship]                                                                                                     |
| 媒体播放器                 | [mpv][mpv]                                                                                                                                    |
| 编辑器                     | [Neovim][Neovim] + VSCode / Zed / Delta                                                                                                       |
| 字体                       | [Nerd Fonts][Nerd fonts]                                                                                                                      |
| 图片查看                   | [imv][imv]                                                                                                                                    |
| 截图                       | Niri 内置截图                                                                                                                                 |
| 录屏                       | [OBS][OBS]                                                                                                                                    |
| 文件系统和持久化           | 当前主机使用 ext4；Apollo 用 `/persistent` 映射选定路径，未启用清空根分区或 Btrfs 快照                                                        |
| Secure Boot                | 当前未启用（历史方案为 [lanzaboote][lanzaboote]，已随主机清理移除）                                                                           |

## 测试与部署

```bash
just hosts                         # 列出主机和类型
just test                          # 部署模式、包源与双平台求值
just test deploy                   # 单独检查部署命令，不连接目标或切换系统
just check                         # 再检查格式和拼写，Linux 还会比对锁屏 PAM 文件
just plan                          # 查看本机默认部署命令
just plan athena build remote      # 只显示远程计划，不发起 SSH
just local build                   # 仅构建本机系统或用户环境
just local                         # 立即切换
just sync-secrets                  # 校验、提交推送 my-secrets 并单独提交 flake.lock
```

`just local test` 会改变当前运行的 NixOS。只检查配置用 `just test`。远端使用目标机的
`origin/main`，不会带上本地未提交的文件。完整模式、配置来源和回滚见[部署命令](./documents/host-shared-modules.md#部署命令)。

相关文档（全部专题见 [文档索引](./documents/README.md)）:

- [全新 NixOS + preservation 部署流程](./documents/fresh-nixos-preservation-deploy.md)
- [通用 NixOS 桌面 host](./documents/generic-nixos-host.md)
- [LUKS + Btrfs 分区示例](./documents/luks-btrfs-layout.md)
- [NixOS 内核策略](./documents/nixos-kernel.md)
- [Limine 启动配置](./documents/limine-boot.md)

### Artemis（macOS）

```bash
# 在 Athena 执行。Artemis 已安装 Lix 和 Homebrew，并保持联网。
just remote-host artemis sync
just remote-host artemis build
just remote-host artemis

# 在 Artemis 本机可使用同一套流程
just local

# 查看当前运行系统的配置提交，或切回上一代
darwin-version --configuration-revision
just darwin-rollback
```

部署命令将 `origin/main` 固定到一个提交，在 `~/nix-config-deploy`
构建并激活同一个产物。`~/nix-config` 供编辑使用。`sync` 只更新部署检出，`build`
保留构建结果供检查。正式激活需要 Artemis 的 sudo 认证。

## 参考文档

- [NixOS Manual](https://nixos.org/manual/nixos/unstable/)
- [Nix Reference Manual](https://nix.dev/manual/nix/latest/)
- [nix.dev](https://nix.dev/)
- [Home Manager Manual](https://nix-community.github.io/home-manager/)
- [nix-darwin Manual](https://nix-darwin.github.io/nix-darwin/manual/)
- [NixOS Wiki](https://wiki.nixos.org/)

[Niri]: https://github.com/YaLTeR/niri
[Kitty]: https://github.com/kovidgoyal/kitty
[Ghostty]: https://github.com/ghostty-org/ghostty
[Nushell]: https://github.com/nushell/nushell
[Starship]: https://github.com/starship/starship
[Fcitx5]: https://github.com/fcitx/fcitx5
[rime]: https://wiki.archlinux.org/title/Rime
[rime-ice]: https://github.com/iDvel/rime-ice
[Btop]: https://github.com/aristocratos/btop
[mpv]: https://github.com/mpv-player/mpv
[Neovim]: https://github.com/neovim/neovim
[imv]: https://sr.ht/~exec64/imv/
[OBS]: https://obsproject.com
[Nerd fonts]: https://github.com/ryanoasis/nerd-fonts
[catppuccin-nix]: https://github.com/catppuccin/nix
[NetworkManager]: https://wiki.gnome.org/Projects/NetworkManager
[tuigreet]: https://github.com/apognu/tuigreet
[dux-files]: https://github.com/duxlabs-dev/dux-files
[Btrfs]: https://btrfs.readthedocs.io
[LUKS]: https://wiki.archlinux.org/title/Dm-crypt/Encrypting_an_entire_system
[lanzaboote]: https://github.com/nix-community/lanzaboote
[noctalia]: https://github.com/noctalia-dev/noctalia
