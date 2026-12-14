# artemis 磁盘清理与应用纳管

artemis 的 245 GB APFS 容器包含独立的 `/nix`
卷。应用选择由 nix-config 声明；macOS 自带组件和外部 Lix 安装保留。系统代际保留策略见
[Nix GC](./nix-gc.md)。

## 应用集合

`modules/darwin/apps.nix` 与 `hosts/darwin-artemis/default.nix` 合并后声明 22 个 Homebrew
cask、7 个直接 formula 和 2 个 tap。

| 用途             | Homebrew cask                                                                                   |
| ---------------- | ----------------------------------------------------------------------------------------------- |
| 桌面与输入       | `wetype`、`squirrel-app`、`zen`、`google-chrome`、`zed`、`nikitabobko/tap/aerospace`、`ghostty` |
| 网络             | `tailscale-app`、`chen08209/tap/flclash`                                                        |
| 菜单栏           | `stats`、`jordanbaird-ice`                                                                      |
| 沟通与文档       | `wechat`、`feishu`、`tencent-meeting`、`notion`、`typora`、`obsidian`                           |
| 播放、认证与传输 | `iina`、`ente-auth`、`localsend`                                                                |
| 截图与剪贴板     | `shottr`、`maccy`                                                                               |

FlClash 的 trusted
cask 与作者 tap 由主机模块声明，共享模块不重复声明。Tailscale 和鼠须管是 pkg 型 cask，应用不在
`/Applications` 的 cask 记录里，归属看 `pkgutil --pkgs` 的 `com.tailscale.ipn.macsys` 和
`im.rime.inputmethod.Squirrel`。微信输入法的 cask 把 `WeType.app` 装进
`/Library/Input Methods`，同样不出现在
`/Applications`；安装后需注销重登，并在“系统设置 → 键盘 → 输入法”里添加一次。

鼠须管和微信输入法装进系统目录需要管理员权限，而激活时的 `brew bundle`
以普通用户运行。新声明这类 cask 时，先在 artemis 的终端执行一次 `brew install --cask <名称>`
并输入密码，再部署声明；否则激活会在安装这一步失败。

7 个直接 formula 为
`bash`、`wget`、`curl`、`aria2`、`m-cli`、`gnu-sed`、`gnu-tar`，另保留它们的依赖。`/opt/homebrew/bin/bash`
是当前 SSH 登录 shell，不能因精简而移除。

Homebrew 在激活时采用 `cleanup = "uninstall"`，按声明删除多余软件，保留个人数据；不采用
`zap`。激活时不更新仓库、不升级软件。生成的 Brewfile 通过 `HOMEBREW_BUNDLE_FILE` 生效，核对用
`brew bundle check --no-upgrade`；显式更新受管软件时使用
`brew update`、`brew bundle upgrade`。Homebrew 的二进制版本不由 `flake.lock` 锁定。

## 四个 Nix 应用

| 应用           | 固定版本           | 来源                                                 |
| -------------- | ------------------ | ---------------------------------------------------- |
| QQ             | `7.0.5-2026-12-02` | 腾讯官方签名接口换取固定 DMG 的临时下载地址          |
| 网易云音乐     | `3.1.14.3459`      | 网易官方 Apple Silicon DMG；请求带浏览器标识与来源页 |
| Type4Me 云端版 | `2.8.0`            | 官方 GitHub release                                  |
| Magpie 桌面端  | `0.1.5458`         | 官方 GitHub release 的 Apple Silicon zip             |

包定义在 `overlays/darwin-apps/`，只在 Darwin 生效。完整下载内容通过固定 SHA-256 校验；用 `_7zz`
解包，不挂载 DMG，不执行修改 Mach-O 的 fixup，保留上游签名。网易云的 HFS+ 分区数据短于卷头声明的大小，先导出分区、补零到声明大小，再解出文件。

Magpie 桌面端是 zip 包，用 `unzip` 解出 `magpie.app`；它是 J1900 网关的客户端，用法见
[Magpie](./magpie.md)。

系统激活把应用发布到 `/Applications/Nix Apps`。`/Applications` 下的
`QQ.app`、`NeteaseMusic.app`、`Type4Me.app`
是指向该目录的符号链接，Dock 和登录项沿用原路径。更新任一应用时同时修改包定义里的版本、下载地址和 SHA-256，再部署。

## 独立安装边界

多数 CLI 由 Nix/Home
Manager 提供。OMP 和 Herdr 沿用仓库记录的独立安装约定：OMP 使用用户级 Bun，Herdr 使用官方校验过的二进制，配置仍由仓库维护，见
[安装边界](./application-version-audit.md)、[Herdr](./herdr.md)、[OMP](./omp-models.md)。这两项不按闲置手工软件删除。

Tern 由 Home Manager 提供。`home/base/gui/tern.nix` 维护固定入口
`~/Applications/Tern.app`，AeroSpace 自启动和 Tern 自己写的远程服务任务 `so.stencil.tern.remote`
都使用这个路径，不再引用 `nix profile` 的 store 路径。Tern 的远程服务任务不由 Nix 声明，重新执行
`tern remote install --user` 会写回当时的绝对路径。

未声明的 npm 全局 Codex、OpenCode、OpenClaw、agent-browser、clawhub、jev-browser、Yarn、重复 Bun，以及 uv 的 Kimi、trafilatura、nano-pdf、Claude 独立程序和旧 GitKraken
CLI 已移除；认证、会话和配置目录保留，需要时重新安装或加入声明。

## 系统级清理

Office、OneDrive、旧 WeMeeting、Zoom、macFUSE、Remote
Desktop 及其安装记录、更新任务和特权组件已移除。Docker Desktop、Clash
Verge、向日葵留下的特权组件、坏入口和已移除会议软件的音频插件也已清理。独立 pkg 安装的 Pandoc 已移除，使用 Nix 提供的版本。手工安装的 Shottr 和 WeType 本体已移除，改由上面的 cask 提供；WeType 的个人词典数据保留。

保留应用自带的组件不属于残留：腾讯会议的系统音频插件
`/Library/Audio/Plug-Ins/HAL/WMAudioPlugin.driver` 随应用保留。

Codex 旧 computer-use 授权插件引用了锁屏规则。卸载时先恢复安装前保存的 `system.login.screensaver`
规则，再删除自定义授权项和插件。恢复资料保留在
`/var/root/codex-authorization-before-removal.*`。不能直接删除仍被授权规则引用的插件。

HighPoint 驱动由 macOS 的 `com.apple.files.data-template`
安装，保留；`systems.lix.nix-installer.nix-hook`、Nix daemon、苹果音频插件与密码扩展、Command Line
Tools、Tailscale 扩展属于系统或现有运行环境，保留。

## 空间与后续维护

2026-12-06 清理前可用空间约 2.9 GiB，清理、部署和回收后约 105
GiB。主要来源：1 月构建中断留下的单个目录 `/nix/var/nix/builds/nix-28889-203003152`（约 21
GiB）、Office 与其他手工应用及其特权组件、旧系统代际和临时构建（回收 3997 个路径，约 9.6
GiB）、旧 npm/uv 工具、Homebrew 缓存与回收站。

构建临时目录不属于任何 Nix 闭包，`nix-collect-garbage`
不会回收。目录的修改时间不能证明没有构建在使用它，所以定时任务不清理这类目录；确认没有构建进程和打开句柄后，按
[Nix GC](./nix-gc.md) 的手动步骤删除。外部 Lix 当前
`keep-failed = false`，新构建不会默认保留失败目录。

- 系统代际每周只保留最近 3 代；用户 profile 旧代际按 7 天清理。经 daemon 的回收遇到带 `.app`
  的死路径会被 macOS 应用管理保护中止，彻底回收的方法见 [Nix GC](./nix-gc.md)。
- `result`、direnv 和手工安装 profile 的链接仍是 GC 根；先确认归属，再删除过期链接并回收。
- Colima 的旧容器、镜像和卷已清空。数据盘需回收时执行 `colima ssh -- sudo fstrim -av`。
- Chrome 的 `code_sign_clone.*` 仅在确认没有打开句柄后清理；`du` 会高估 APFS 克隆占用，空间变化以
  `df` 为准。
- 本次清空了回收站里已卸载应用留下的本体。个人文件、浏览器资料、聊天记录、认证和
  `~/Library/CloudStorage` 不属于软件残留，不随清理删除。
- Preboot 中暂存的 macOS 更新由系统更新和重启流程处理，不手删。

## 部署和恢复

按 `just remote-host artemis`（`scripts/deploy-remote.sh`）从 `origin/main`
的固定提交构建、激活，不能用落后的个人检出覆盖部署配置。声明外的 pkg 型 cask 必须先清掉特权组件和 brew 记录，否则
`cleanup = "uninstall"` 会在激活中断。

AeroSpace 不读系统代际里的配置：`~/.aerospace.toml` 解析到 `~/nix-config` 检出中的
`home/darwin/aerospace/aerospace.toml`，部署脚本不更新这个检出。部署的提交改了该文件时，部署后在 artemis 上把
`~/nix-config` 快进到该提交并执行 `aerospace reload-config`，否则窗口规则停留在检出所在的旧提交。

恢复应用应先改对应的 `homebrew.casks` 或
`environment.systemPackages`，再部署；不要直接把手工旧本体放回受管目录。系统回滚可用
`sudo -H /run/current-system/sw/bin/darwin-rebuild --rollback`，个人数据由恢复后的应用读取。

参考：[Homebrew Bundle](https://docs.brew.sh/Brew-Bundle-and-Brewfile)、[nix-darwin Homebrew 模块](https://github.com/lnl7/nix-darwin/blob/4cff07de74b50e64bdd68cd4e722ab5b6b35ee48/modules/homebrew.nix)、[macFUSE](https://github.com/macfuse/macfuse)。
