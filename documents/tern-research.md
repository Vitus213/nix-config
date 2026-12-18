# Stencil Tern 安装与配置

本仓库使用 [Stencil Tern](https://stencil.so/tern)。Linux 由 Tern 自行更新，macOS 由 Nix 固定版本。
`overlays/tern/default.nix` 提供 `pkgs.tern-stencil`，命令名为 `tern`。`tern.build`
的同名产品和 nixpkgs 的 `pkgs.tern` 数据库迁移工具都不用于本配置。

## Linux 首次安装与自动更新

Apollo 和 Athena 的 NixOS 配置使用 `overlays/tern/linux.nix`
提供启动器、桌面菜单、URL 处理和运行库。 `modules/nixos/desktop/fhs.nix` 启用
[nix-ld](https://github.com/nix-community/nix-ld)，让官方原版程序在 NixOS 上运行。启动器从
`$XDG_DATA_HOME/tern/build/tern` 执行它，默认位置为
`~/.local/share/tern/build/tern`。程序和所在目录都需要当前用户可写。构建启动器不需要下载受限安装包。

新机器首次安装时，用受邀账号登录[官方构建站](https://build.stencil.so/tern)，下载 Linux x86_64 的
`.tar.gz`，对照页面上的 SHA-256 核验文件。不要把登录凭据、带认证的链接或安装包提交到仓库。以 Apollo 使用的 0.9.54 为例，在 Bash 中执行以下命令。安装其他版本时替换文件名和对应的官方摘要。

```bash
(
  set -eu
  archive="$HOME/Downloads/Tern-0.9.54-linux-x86_64.tar.gz"
  printf '%s  %s\n' 7ca5ede7d935819c190b02e35c93095f937c379dfce32aa251b2b88bb7c84ac6 "$archive" | sha256sum -c -
  dir="${XDG_DATA_HOME:-$HOME/.local/share}/tern/build"
  mkdir -p "$dir"
  tmp=$(mktemp "$dir/.tern.XXXXXXXX")
  trap 'rm -f "$tmp"' EXIT
  tar -xOzf "$archive" tern/tern > "$tmp"
  chmod 755 "$tmp"
  "$tmp" --version
  mv -T "$tmp" "$dir/tern"
)
```

示例摘要只用于核验该文件。Nix 启动器不固定 Linux 程序版本，也不会在系统切换时重新复制旧程序。
`home/base/gui/tern.nix` 在 Home Manager 激活时将 `~/.config/tern/settings.json` 中的 `auto_update`
设为 `true`，同时关闭[自动 ACP](#tern-auto-acp)。登录 Tern 内的 Stencil 账号后，在 **Settings →
General** 确认 **Update automatically**
已开启。按[官方更新说明](https://docs.stencil.so/tern/guide/getting-started.md#updates)，运行中的 Tern 每小时检查一次，后台下载，退出应用时安装。**Check
for updates** 可立即检查， **Restart to update**
可立即应用已下载的版本。无需每天重建系统或定时重启。

### 从旧 Nix 包迁移

先安装上面的原版程序，再部署新配置。若 `type -a tern` 显示用户 profile 优先于 Home Manager，用
`readlink -f ~/.nix-profile/bin/tern` 确认是否仍在使用旧版。在 Home Manager 的新启动器生效后，可用
`nix profile remove tern-stencil` 移除旧的重复条目。独立安装启动器时，在仓库根目录运行
`nix build .#nixosConfigurations.apollo.pkgs.tern-stencil`，再用 `nix profile add ./result`
加入没有同名条目的 profile。Athena 将 `apollo` 改为 `athena`。

首次迁移改变了程序路径，旧版 `tern restart`
可能仍打开只读的旧程序。确认会话 daemon 正在运行后，从菜单退出 Tern，再从桌面入口打开新版。保留终端标签页，避免逐个关闭运行中的程序。用
`tern --version` 和下方的进程检查核对结果。

已启用远程服务的主机用 `systemctl --user show tern-remote.service -p ExecStart` 检查路径。新版
`tern remote install --user` 报告 `kept` 时会保留旧单元。若路径仍在旧的 `/nix/store` 中，将
`~/.config/systemd/user/tern-remote.service` 的 `ExecStart` 可执行文件改为用户目录中
`tern/build/tern` 的绝对路径，保留原来的 `--state-dir` 和其他参数。确认没有远程客户端正在使用后执行
`systemctl --user daemon-reload` 和
`systemctl --user restart tern-remote.service`，核对服务状态和主进程路径。仅安装桌面端不会开启远程服务。详见[官方远程服务手册](https://docs.stencil.so/tern/guide/remote.md#serving-this-machine)。

## macOS 安装与升级

`overlays/tern/darwin.nix` 使用 `requireFile` 固定 ARM64 DMG 为 **0.9.21 (bde0861)**。`undmg`
解包后通过 `dontFixup` 保留签名应用、动态库和 daemon helper，App 外另提供 Bash 包装器。Home
Manager 将 `~/Library/Application Support/Tern/settings.json` 中的 `auto_update` 设为 `false`。

从官方下载 `Tern-0.9.21-macos-arm64.dmg`，SHA-256 为
`9ecc90f95857af7c3f58bf2724ade7e9737c14791bc6fecee39542539df4f594`。在 Artemis 导入并保留 GC 根，升级时同步修改 DMG 版本和哈希。

```sh
source_path=$(nix-store --add-fixed sha256 "$HOME/Downloads/Tern-0.9.21-macos-arm64.dmg")
nix-store --realise "$source_path" --add-root "$HOME/.local/state/tern-nix-source-macos"
```

Artemis 可从 `~/Applications/Tern.app` 启动。SSH 环境可用
`/nix/var/nix/profiles/default/bin/nix-store` 和同目录下的 `nix`。独立安装时 Lix 2.93.0 使用
`nix profile install ./result`。首次安装已验证签名与实际窗口，签名身份为 Can Boluk (VTLHGQC72S)。

## 使用与设置

```sh
tern                  # 打开终端工作区
tern ~/nix-config     # 在指定目录打开
tern --version
```

macOS 也可直接从 `~/Applications/Tern.app`
打开。窗口关闭后 daemon 可以继续保留 shell；不要为更新验证运行会终止 session 的 daemon stop。
[官方架构](https://docs.stencil.so/tern/concepts/architecture.md)。

### 登录自启动与工作区 1

- Apollo、Athena：通过 `home/linux/gui/base/xdg/autostart.nix` 登录自启动 Tern；
  `home/linux/gui/niri/conf/windowrules.kdl` 将 `so.stencil.tern` 窗口放入 `1terminal`
  并最大化。两台当前用户的 XDG autostart 条目已安装，无需等待整机 switch。
- Artemis：AeroSpace 已设置登录启动，`after-startup-command` 打开 `~/Applications/Tern.app`；
  `on-window-detected` 将 Tern 平铺到
  `1Terminal`。配置已同步并 reload。实测配置校验及启动命令成功；Tern 进程运行，但本次远程查询中 AeroSpace 未枚举出其窗口，因而 macOS 实际窗口位置尚未验收。未重启或重新登录验证完整登录流程。
- 启动对象是桌面窗口；不新增网络监听，也不重启 Athena 既有 remote service。
- 撤销时移除对应 autostart 项、AeroSpace 启动命令和窗口规则，并清除两台 Linux 的
  `~/.config/autostart/so.stencil.tern.desktop`。

默认 agent 命令为 `omp`，使用已有 OMP 的配置及登录。Tern 另有 Managed
OMP 功能，会自行下载 OMP 并优先放入 pane
PATH；这是独立管理机制，不等于系统已有的 bun 安装。要使用现有 OMP，在 Settings →
Agents 的 OMP 管理项选择 **Stop Managing**，再在 shell 中检查
`command -v omp`。Apollo 本次已执行 Stop Managing；初次隔离试跑遇到的 managed
OMP 下载 EOF 不影响 Nix Tern 包和现有 OMP。未验证真实模型推理或 TSP 会话。

<a id="tern-auto-acp"></a>

### 关闭自动 ACP

`home/base/gui/tern.nix` 在 Apollo、Athena 和 Artemis 的用户级 `settings.json` 中设置
`agents.auto_acp = false`，保留其他代理设置、主题和快捷键。Tern 的
[Open agent commands as ACP chats](https://docs.stencil.so/tern/guide/agents.md#other-agents-acp)
关闭后，新的终端直接运行 `agy`、`claude`、`codex` 和
`copilot`，可使用[自己的 shell 别名](./orca.md#三台工作站的终端命令)。仍可手动启动 ACP。

在命令面板执行 **Reload settings**，再打开新终端。支持该选项的版本可在 **Settings → Agents → ACP
chats** 检查开关，旧 shell 已加载的函数会保留到退出。要长期恢复自动接管，在模块里移除对
`agents.auto_acp` 的赋值并重新部署，然后在设置中开启该选项。

三台工作站的交互式 `agy` 和 `agy-astra` 使用[按窗格恢复对话](./orca.md#agy-tern-resume)。Tern
[原生恢复](https://docs.stencil.so/tern/guides/hooks.md#the-reopen-filter)继续处理 OMP 和手动打开的 ACP 会话。

### Apollo 隐藏 OMP 实时计时器

Apollo 的 Tern 窗口启用 `hide-omp-timers`
样式插件，本地和远程 OMP 会话都保留原生界面。工作栏和运行中的工具卡片不显示实时计时，工具完成后仍显示耗时。这样可以减少计时器每次更新时引起的整窗抖动，见
[Tern #481](https://github.com/stencil-hq/tern-sdk/issues/481)。其他电脑上的 Tern 窗口不受影响。

`hosts/olympians-apollo/home.nix` 将插件放在 `~/.config/tern/plugins/hide-omp-timers/`。用
`tern plugin list`
查看加载状态。运行 OMP 任务时检查工作栏和工具卡片，完成后检查耗时。要恢复实时计时，在 Tern 的
**设置 → 插件** 中关闭本机的 **隐藏 OMP 实时计时器** 即可，无需重启会话。

## 验证与回滚

`tern --version`
显示下次启动使用的版本。窗口、会话 daemon 和远程服务可以分别运行不同版本。首次从只读 Nix 包迁移时，旧进程的可执行文件路径没有被覆盖。用
`tern inspect --json` 检查现有连接，用 `readlink /proc/<PID>/exe`
核实各进程路径。应用内更新时，Linux 的
[原地升级](https://docs.stencil.so/tern/concepts/lifecycle.md#daemon-restart-and-upgrade)可保留 shell 和运行程序。

Linux 回滚启动器可使用 Nix 代际。要回退 Tern 本身，先保存工作、暂停自动更新，用上面的步骤安装对应旧版的官方包，然后重新打开应用。要长期关闭自动更新，需同步修改
`home/base/gui/tern.nix`，否则下次激活会恢复自动更新。macOS 通过回退 DMG 版本和哈希并重新部署来回滚。保留用户设置和会话数据。
