# Orca 桌面应用

本文记录 Orca 在 NixOS 桌面与 macOS 上的安装入口、Antigravity
CLI（`agy`）的接入方式和验证方法。Google账号、额度与政策边界见
[Google AI Ultra 与 Antigravity 接入调研](./antigravity-research.md)。

## 是什么

Orca（[stablyai/orca](https://github.com/stablyai/orca)，MIT，[orca.dev](https://orca.dev)）是多 agent 编排桌面应用：worktree 隔离、并行 agent、结构化聊天界面、终端、浏览器和 Bots。

它自己不实现 Antigravity 接入，只启动本机的官方 `agy`：聊天界面走 `agy acp`，终端里直接运行
`agy`，登录流程也由 `agy`
完成。Orca 维护者在 2026-12-03 的[声明](https://github.com/stablyai/orca/issues/55624)里对照 Google 条款第 6 条说明了这种用法：原版 harness、受支持的接口，凭据由
`agy` 保管。

## 当前配置

| 组件                  | 版本            | 入口                                                                                               |
| --------------------- | --------------- | -------------------------------------------------------------------------------------------------- |
| Orca（NixOS）         | `1.4.305`       | `pkgs.stably-orca`，`overlays/stably-orca/default.nix`，由 `home/linux/gui/base/misc.nix` 安装     |
| Orca（macOS）         | 随 Homebrew tap | `modules/darwin/apps.nix` 的 cask `stablyai/orca/orca`，tap `stablyai/orca`                        |
| Antigravity CLI `agy` | `1.5.32`        | flake input `antigravity-nix` 的 `google-antigravity-cli`，`home/base/tui/dev-tools.nix`，三台都装 |

- **NixOS 打包方式**：官方 Linux AppImage 用 `appimageTools.wrapAppImage`
  封进 FHS 沙箱，额外只读挂载 `/etc/agenix`；桌面入口是 `orca`，启动器的 `SHELL`
  设为 Nushell。nixpkgs 没有 Orca，`pkgs.orca` 是 GNOME 屏幕阅读器，不能替代。
- **自启动与窗口**：登录 niri 会话后自动启动（`home/linux/gui/base/xdg/autostart.nix`），窗口按
  `app-id="orca"` 进 `3code` 工作区并最大化。
- **macOS 的 cask 名要带 tap**：裸的 `orca` 是 Homebrew 里另一个 Plotly 应用。
- **`agy` 用社区 flake，不用 nixpkgs 的 `antigravity-cli`**：Linux 上 `agy`
  的终端沙箱只挂 FHS 路径，社区包在 `bin/agy` 外加了一层启动器，把 Nix store 的只读规则写进用户的
  `agy` 设置；否则沙箱助手无法重新执行自己（jacopone/antigravity-nix issue #167）。
- **版本随 `flake.lock`**：更新 `agy` 执行 `nix flake update antigravity-nix`；更新 Orca 改
  `overlays/stably-orca/default.nix` 里的 `version` 和 `hash`。

## 三台工作站的终端命令

Apollo、Athena 和 Artemis 上新开的交互式 shell 中，`agy` 和 `agy-astra` 默认带
`--dangerously-skip-permissions`。这个[官方参数](https://antigravity.google/docs/cli/reference#command-line-flags)会自动批准工具请求，命令能以当前用户的权限读写文件。只在可信项目中使用。

- `agy` 沿用官方 CLI 和各机的登录。`home/base/core/shells/default.nix`
  为 Bash、Nushell 和启用的 Zsh 提供 `agy` 和 `agy-astra`
  两个别名。直接启动可执行文件的应用不会展开 shell 别名。
- `agy-astra` 默认用 Magpie 的 `codex/gpt-6.3-astra`。运行 `agy-astra models` 查看当前目录，用
  `agy-astra --model auto/deepseek-v4-pro` 这样的完整 ID 启动，或在会话中用 `/model`
  切换。启动参数也接受短名 `astra` 和 `glm-5.4`，后者对应 `auto/glm-5.4`。
- `agy-astra` 每次启动会话时用本机 `~/.omp/agent/models.yml` 中的 Magpie 地址和凭据读取
  `/v1/models`。若默认模型已关闭，请用 `--model`
  指定其他 ID。网关不可达或目录为空时，启动器会报错退出。
  `home/base/tui/dev-tools.nix` 安装的 `agy-astra.js`
  在没有显式权限参数时补上自动批准选项，仅在本机临时端口转发本次目录中的模型请求，退出时关闭端口。
- 三台机器上的 `/etc/antigravity/admin_settings.json` 由 `hosts/_shared/agy.nix`
  生成。系统策略优先于启动器提供的模型目录，其中 `auto/glm-5.4`
  的上下文上限为 1,000,000，输出上限为 131,072。启动器提示目录变化时，先运行
  `agy-astra --export-model-ids`，核对结果后更新
  `hosts/_shared/agy-models.json`，再重新部署。要撤销目录更新，恢复该文件的上一版并重新部署。
- [Tern 关闭自动 ACP 接管](./tern-research.md#tern-auto-acp)后，在新 shell 中用
  `which -a agy agy-astra`（Nushell）或 `type -a agy agy-astra`（Bash）检查入口，用 `agy --version`
  和 `agy-astra --version` 检查 CLI 能否启动。

单次取消自动跳过权限可追加 `--dangerously-skip-permissions=false`，此时仍要检查本机 `/config`
中的权限。永久撤销时删除 `agy`、`agy-astra` 两个别名和 `agy-astra.js`
中默认添加这个参数的代码，重新部署并打开新 shell。

<a id="agy-tern-resume"></a>

### 在 Tern 重启后接回 AGY 对话

Apollo、Athena 和 Artemis 登录后，Tern 重新打开原窗格时，会用原来的 `agy` 或 `agy-astra` 加
`--conversation`
接回已保存的对话。同一目录的多个窗格分别恢复。恢复后可以继续输入，未发送的文字、已中断的命令和模型任务不会重放。需要手动选择时，在原目录启动相同入口并输入
`/resume`。见 [AGY 会话说明](https://antigravity.google/docs/cli/conversations)。

- `home/base/tui/dev-tools.nix` 为三端启用
  `agy-tern.py`。它每两秒检查一次默认 Tern 实例中由 Bash 启动的前台 AGY，按当前对话锁更新
  `~/.gemini/tern-resume/`。`/resume`
  切换后以新锁为准。文件仅本机用户可读，不写入提示词、对话正文或网关密钥。
- 支持 OSC 7577 的 Tern 会在首次提示符处调用 `~/.local/libexec/agy-tern-resume`。未登记的普通 `agy`
  由新版 Tern 重放命令时接回，未登记的 `agy-astra`
  和旧版 Tern 由 Bash 启动钩子接回。每个窗格只恢复一次。
- 重启时沿用启动模型、权限、沙箱、模式和推理强度参数。会话内的 `/model`
  选择仍由 AGY 管理。登录时若网络尚未就绪，`agy-astra`
  会短暂等待 Magpie 模型目录。连接失败时可在网络恢复后手动选择对话。
- 仅在新的 Tern 守护进程启动原窗格的 Bash 时尝试一次。目录不符、对话缺失或已被占用均跳过。OMP、ACP、打印模式和带临时
  `--settings`
  的会话不接管。主动退出 AGY 并回到 shell 后，下一次检查会清除该窗格的记录。关闭窗格后不会另建窗口。
- Linux 用 `systemctl --user status agy-tern`，macOS 用
  `launchctl print gui/$(id -u)/org.nix-community.home.agy-tern`
  查看服务。在两个同目录窗格打开不同的已保存对话，核对记录中的 `conversation` 和
  `cwd`。要停用，回退上述模块中的用户服务和 Bash 启动配置后重新部署，移除 `~/.gemini/tern-resume/`
  下的记录即可。保留 `~/.gemini/antigravity-cli/` 中的对话库。

<a id="apollo-上的-cli-全局权限"></a> <a id="athena-agy-permissions"></a>

## Apollo 和 Athena 的 CLI 全局权限

`~/.gemini/antigravity-cli/settings.json`
是当前用户的可写文件。以下五项由两台机器分别设置，独立于上面的启动参数。Nix 不会将这些权限同步到其他主机。

```json
{
  "agentMode": "accept-edits",
  "toolPermission": "always-proceed",
  "allowNonWorkspaceAccess": true,
  "enableTerminalSandbox": false,
  "artifactReviewPolicy": "always-proceed"
}
```

CLI 可以读写工作区外的文件，执行命令时关闭终端沙箱，默认自动批准工具调用和编辑，生成计划后可直接继续。显式的
`ask`、`deny` 规则和系统权限仍然生效。只在信任项目内容时使用。新开 `agy` 后用 `/config`
检查。恢复默认行为时只删除这五项，保留 `permissions` 和其他偏好，重新启动 CLI。详见
[官方设置说明](https://antigravity.google/docs/settings?tab=cli)。

`agy` 启动时会省略等于默认值的字段。1.5.28 中 `enableTerminalSandbox` 默认为 `false`，因此在
`accept-edits` 模式下，即使该字段消失，终端沙箱仍默认关闭。

## 用 Antigravity 额度

Orca 不替你装 `agy`，也不接管登录。首次使用：

1. 在终端确认 `agy --version` 有输出。
2. 打开 Orca，在 Settings → Agents 里点 Refresh，Antigravity 一行应显示为已安装。
3. 新建 Antigravity 聊天，按提示用 Google 账号登录。登录流程由 `agy` 自己完成（`agy acp --login`）。

- 这条路走 Antigravity 额度（Ultra 是最高档），和 OMP 里的 Google AI Ultra 试点是两份额度。
- 不要把 `agy` 接进 Magpie 当模型上游：论坛答复把这种形态归入禁止的 “raw model
  proxy”，见调研文档 “Magpie 的结论”。
- `agy` 在 Nix store 里，Orca 提示的 Update（`agy update`）不会生效，按上面的方式更新 flake。
- Orca 的自动编排（worker 结束后自动触发主会话下一轮）是否允许，Google 尚未确认（[antigravity-cli #1993](https://github.com/google-antigravity/antigravity-cli/issues/1993)）。

<a id="agy-notion-mcp"></a>

## 用 agy 和 agy-astra 读写 Notion

Apollo 和 Athena 上的 `agy`、`agy-astra` 都能通过
[Notion 官方 MCP](https://developers.notion.com/guides/mcp/get-started-with-mcp#antigravity)
读取页面。每台机器各自做一次 OAuth 授权，同一用户的两个命令共用该机的授权。`agy-astra`
通过 Magpie 调用模型，读取的内容会进入模型上下文。两条入口都沿用 Notion 账号在工作区的权限，
[终端别名](#三台工作站的终端命令)和
[CLI 全局权限](#apollo-上的-cli-全局权限)可能让写入和删除直接执行。

要在新机器上接入或重新注册，用 Nushell 执行以下命令。`^` 会绕过 shell 别名。

```nu
^agy mcp add --type http notion https://mcp.notion.com/mcp
^agy
```

1. 在 `agy` 里输入 `/mcp`，选中 `notion`，按回车后用方向键选择 `Authenticate`。
2. 在浏览器中确认工作区和授权范围，把回调页显示的授权码直接粘回终端。
3. 回到 `/mcp`，确认 `notion` 显示 `[Authed]` 和工具列表。`agy mcp list` 中的 `enabled`
   只表示已启用。

验证读取时，分别在 `agy` 和 `agy-astra`
中让它搜索同一篇有权访问的页面，再按页面 ID 读取标题和正文首个小节。如果 `agy` 提示
`Individual quota reached`，用 `^agy usage` 查看模型额度。`agy-astra`
可用时可以直接切换命令，无需重新授权 Notion。

`~/.gemini/config/mcp_config.json` 中的注册对当前用户的所有项目生效。CLI 1.5.28 将令牌保存在
`~/.gemini/antigravity-cli/mcp_oauth_tokens.json`。这两个文件由本机 `agy` 管理，Nix 不同步。

要断开本机连接，在 [MCP 管理面板](https://antigravity.google/docs/mcp#antigravity-cli)中选中
`notion`，选择 `Sign Out` 清除本机令牌，再退出 CLI，执行 `^agy mcp remove notion`
删除注册。这会同时断开本机的两个命令。另一台机器保留自己的配置和授权。

<a id="agy-linear-mcp"></a>

## 用 agy 和 agy-astra 访问 Linear

Apollo 和 Athena 分别通过 [Linear 官方 MCP](https://linear.app/docs/mcp) 授权。同一台机器上的 `agy`
和 `agy-astra` 共用当前用户的 `linear` 连接和授权范围。`agy-astra`
读取的工单内容会进入 Magpie 模型的上下文。

在新机器上用 Nushell 注册并启动 CLI。

```nu
^agy mcp add --type http linear https://mcp.linear.app/mcp
^agy
```

1. 在 `/mcp` 里选中 `linear`，按回车，选择 `Authenticate`。
2. 在 Linear 中选择工作区、团队和权限。只需查询时可选 `Read-only`。允许写入后，
   [终端的自动批准设置](#三台工作站的终端命令)可能让修改直接执行。
3. 将回调页显示的一次性授权码粘回发起授权的终端。两台机器分开操作，避免混用授权码。
4. 确认 `/mcp` 显示 `[Authed]`，再分别用两个命令按编号查询一张可见的工单，核对标题和状态。

注册保存在 `~/.gemini/config/mcp_config.json`，令牌由本机 CLI 管理。如需断开，在 `/mcp` 中对
`linear` 选择 `Sign Out`，退出后执行 `^agy mcp remove linear`。这只移除本机两个命令的 Linear 连接。

## 验证

```bash
nix eval --raw .#nixosConfigurations.athena.pkgs.stably-orca.version # 1.4.305
orca --version # 1.4.305
agy --version # 部署后预期 1.5.32
nix flake metadata # antigravity-nix 的 locked rev
# niri 启动后：
niri msg --json windows # Orca 窗口的 app_id 为 orca
```

2026-12-12 实测：Athena 在 generation 33、Apollo 在 generation 104（切换前 103）上 `orca --version`
返回 `1.4.305`，`agy --version` 返回 `1.5.28`；两台未登录时 `agy acp` 的 `initialize` 都返回
`oauth-personal` 等登录方式。Apollo 上启动 Orca 后 `niri msg --json windows` 显示 `app_id` 为 `orca`
的窗口在 3 号工作区。`agy` 的启动器首次运行时会在 `~/.gemini/antigravity-cli/settings.json` 写入 Nix
store 的只读规则。Artemis 切到 `1rbh9n9h…`（切换前 `az3ccykk…`）后 `agy --version` 返回
`1.5.28`，未登录时 `initialize` 同样通过；Orca 是 `/Applications/Orca.app` `1.4.305`（cask
`stablyai/orca/orca`）。

## 回滚

NixOS：删除 `home/linux/gui/base/misc.nix` 的 `stably-orca`、`home/linux/gui/base/xdg/autostart.nix`
的 `orca.desktop`、`home/linux/gui/niri/conf/windowrules.kdl` 的 Orca 规则和
`overlays/stably-orca/`。macOS：删除 `modules/darwin/apps.nix` 里的 cask 和 tap。不再需要 `agy`
时，删掉 `home/base/tui/dev-tools.nix` 里的包和 `flake.nix` 的 `antigravity-nix`。以上都不删除
`~/.orca`、`~/.config/orca` 和 `~/.gemini`。

## 历史

2026-11-08 从仓库移除，2026-12-12 恢复，窗口规则随工作区编号调整改到 `3code`。

## 参考

- Orca 文档：[Install](https://orca.dev/docs/install)、[Antigravity CLI setup](https://orca.dev/docs/agents/antigravity)、[Supported agents](https://orca.dev/docs/agents/supported)
- Orca 关于 Google 条款的声明：<https://github.com/stablyai/orca/issues/55624>
- `agy` 的 Nix 打包：<https://github.com/jacopone/antigravity-nix>
