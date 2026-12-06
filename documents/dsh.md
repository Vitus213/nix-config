# DSH（DeepSeek Harness）本机安装与 Magpie 接入

`dsh` 是 [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness)
的官方 CLI。Athena 装的是 `0.2.2-rc.5`，Apollo 沿用原有的
`0.1.0-rc.6`，两台都接 J1900 的 Magpie 网关。它是本机工具，不进 Nix，也不进本仓库；本页记录位置、用法、配置和回滚。下面各节默认讲 Athena，Apollo 的差异单列。

## 当前配置

| 项目     | 值                                                                                 |
| -------- | ---------------------------------------------------------------------------------- |
| 启动器   | `~/.local/bin/dsh`                                                                 |
| 程序     | `~/.local/share/dsh/lib/node_modules/@deepseek-ai/dsh`（npm 全局安装，私有前缀）   |
| 运行时   | `~/.local/share/dsh/node-v24.22.3-linux-x64`（nodejs.org 官方构建，SHA256 已校验） |
| 配置目录 | `~/.dsh`（`DSH_HOME` 默认值）                                                      |
| 模型通道 | Magpie 网关 `http://192.168.100.3:3425/v1`，provider id `magpie`                   |
| 默认模型 | `auto/deepseek-v4-pro`                                                             |
| 网关 key | `~/.dsh/.credentials.yaml` 的 `refs.MAGPIE_API_KEY`，权限 0600                     |

provider 与默认模型写在 `~/.dsh/profiles/web/cordis.patch.yml` 和
`~/.dsh/profiles/headless/cordis.patch.yml`，两份内容相同：26 个模型全部列出，上下文窗口取自网关
`/v1/models`，`deepseek` 系模型带 `thinkingFormat: deepseek`，其它 profile（`acp`、`sdk`）没有配置。

## 为什么不用 nixpkgs 的 Node

DSH 要求 Node ≥ 24.9，系统 Node 是 22。nixpkgs 的 `nodejs_24` 装上后启动即失败：

```text
node-addon-require-builtin unsupported: Unsupported/no-getter
```

DSH 的 `node-addon-require-builtin` 要在运行时探测 Node /
V8 的私有状态，只对 nodejs.org 官方构建校验过，不匹配就 fail
closed。所以启动器固定使用官方构建，经 nix-ld 运行；升级 Node 时改启动器里的目录名。

## 使用

```sh
dsh web                      # Web UI，自动打开浏览器；监听 127.0.0.1:3080，URL 带 token
dsh web --no-open --port 0   # 不开浏览器，随机端口
dsh headless "任务文本"       # 跑一个任务，结果输出到 stdout
```

Web UI 先选工作区（启动 `dsh` 时所在目录是默认工作区根），权限默认是 Workspace
Write，需要审批的操作会弹窗。其它入口：`dsh --profile acp`（ACP 客户端）、`dsh --profile sdk`（SDK）。

## key 的两处读取方式

- `web` profile 读凭据库 `~/.dsh/.credentials.yaml`，不把 key 放进进程环境。
- `headless`、`acp`、`sdk` 这些 profile 禁用了凭据库，只认启动环境。启动器对非 `web`
  的调用会从同一个文件读出 `MAGPIE_API_KEY` 并导出，所以这些模式下模型跑的命令能看到这个 key。

轮换网关 key：改 `~/.dsh/.credentials.yaml` 里那一行即可，两处都会跟着变；agenix 的 `omp-keys`
与它没有自动同步。

## 验证（2026-11-24，Athena）

- `dsh --version` 返回 `0.2.2-rc.5`；`dsh --profile headless --dump-config` 里 `llm-pi-ai` 有
  `magpie` 路由， `agent-default-model` 为 `magpie / auto/deepseek-v4-pro`。
- `dsh headless "只回复两个字母：OK"` 输出 `OK`；J1900 的 `~/.config/magpie/usage.jsonl` 有两条
  `agent: dsh` 记录，`req: group/auto-deepseek-v4-pro`、`provider: deepseek`、`status: 200`。
- `dsh web --no-open` 监听 `127.0.0.1:3080`；不带 token 访问返回 401；页面标题
  `DeepSeek Harness`，输入框默认模型显示「DeepSeek V4 Pro [deepseek]」。

没有验证的部分：Web UI 里实际发一轮带工具调用的任务、`acp` / `sdk` profile、其它主机。

安装时 npm 11.19 默认不执行依赖的 install 脚本（`koffi`、`node-pty`、`protobufjs`），无头推理和 Web
UI 启动不受影响；用到终端类工具时如果报错，按 npm 提示用 `--allow-scripts` 重装。

## Apollo（DSH 0.1.0-rc.6）

Apollo 上的 DSH 是原有安装，没有重装：`~/.npm/bin/dsh` 是一个 `sh` 包装，用系统 Node 22 加
`--expose-internals` 启动。这个版本的配置在 `~/.dsh/settings.yaml`，按条目 id 分段。

- `llm-pi-ai.providers.magpie`：Magpie 路由，26 个模型，字段与 Athena 相同，没有 `headers`。
- `agent-default-model`：`magpie / group/deepseek-v4-flash`，`reasoningEffort: high`，沿用原来默认的 flash 档。
- `llm-deepseek`（百炼网关的 4 个 DeepSeek
  V4 模型）原样保留，模型选择器里可以切回。改动前的文件备份在
  `~/.dsh/settings.yaml.bak-20261124-before-magpie`。
- 网关 key：`~/.dsh/.credentials.yaml`，0600。0.1.x 的格式是「引用名: 值」的平铺映射（`MAGPIE_API_KEY: …`），没有
  `version` / `refs` 包装。这个版本的 `headless` profile 没有禁用凭据库，不需要导出环境变量。

rc.6 的调用要带 profile：`dsh --profile web`、`dsh --profile headless "任务"`。

验证（2026-11-24）：`dsh --profile headless "只回复两个字母：OK"` 输出 `OK`，J1900 网关审计有
`req: group/deepseek-v4-flash`、`provider: deepseek`、`effort: high`、HTTP
200 的记录。没有验证 Apollo Web UI 里的模型选择器，默认模型只对新建会话生效。

## 升级与回滚

升级：把官方 Node 解压到 `~/.local/share/dsh/` 并改启动器；DSH 用同一个 Node 下的 npm 执行
`npm install -g --prefix ~/.local/share/dsh @deepseek-ai/dsh@<版本>`。DSH 处于 developer
preview，升级前先看它的 upgrade guide，profile 配置格式可能变化。

回滚：删除 `~/.local/bin/dsh`、`~/.local/share/dsh`、`~/.dsh`。系统 Node 与 Nix 配置都没有被改动。
