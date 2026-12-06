# Nushell AI Agent 快捷命令

当前配置通过用户级包管理器安装更新频繁的 AI Agent CLI，并在 Nushell 启动配置里提供全权限快捷命令。

配置入口：

- `home/base/core/npm.nix`：安装 `bun`（OMP 运行时，`cli.js` shebang 为 `#!/usr/bin/env bun`）与
  `pnpm`，并通过会话环境变量 `NPM_CONFIG_PREFIX` 把 `npm install -g` 的用户级安装前缀固定为
  `~/.npm`。
- **OMP（bun 全局安装）**：`bun install -g @oh-my-pi/pi-coding-agent`，更新用
  `bun update -g @oh-my-pi/pi-coding-agent`，与 nix-config 解耦。全局 bin 在
  `~/.cache/.bun/bin`（bun 1.3.x 默认位置）。
- `home/base/core/shells/default.nix` 和 `home/base/core/shells/config.nu`：把 `~/.npm/bin`、
  `~/.cache/.bun/bin`、`~/.local/bin` 加入 shell `PATH`。
- `home/base/tui/shell/default.nix`：定义 Nushell 快捷命令。
- `~/.omp/agent/models.yml`：OMP 模型 catalog。由 nix-config 模板 `home/base/core/omp-models.yml.in`
  生成并软链接（key 经 my-secrets/agenix 注入；直接编辑可即时覆盖，`omp-sync-models`
  重置为模板版）。provider 以模板为准：`openai`、`scitrace`（Claude 系列）、`sci-plus`、`sci-pro-special`、`gemini`
  （均走 scitrace 中转）、`glm`（GLM Coding Plan）与官方 `deepseek`，详见
  [omp 模型配置](./omp-models.md)。
- `~/.omp/agent/config.yml`：OMP 用户级角色配置（可写普通文件，曾由 home-manager `programs.omp`
  声明式接管，因 store 只读导致 omp 写 `.lock` 失败已解绑）。`enabledModels` 与 `modelProviderOrder`
  覆盖上述 7 个模板 provider；`deepseek/*` 的 fallback 链为 `openai/gpt-5.6-sol`。

## 安装和更新

OMP 使用官方推荐的 bun 全局安装，更新不经过 nix-config：

```bash
bun install -g @oh-my-pi/pi-coding-agent     # 安装
bun update -g @oh-my-pi/pi-coding-agent      # 更新
```

`bun` 本身由 `home/base/core/npm.nix` 安装；去掉它会让 `omp` 无法启动。全局安装只需在首次或
`~/.cache/.bun/bin/omp` 丢失时执行。OMP 版本更新无需 `nix flake update omp` 或
`just local`。全局二进制位于 `~/.cache/.bun/bin/omp`，shell `PATH` 已含该目录（nushell `config.nu` /
bash `default.nix`）。

OpenCode 使用 npm 安装或更新（更新频繁，不通过 Nix 固定）。安装前缀由 `NPM_CONFIG_PREFIX`
提供，不需要再执行 `npm config set prefix`：

```bash
npm install -g opencode-ai@latest
```

安装后应能看到：

```bash
omp --version
opencode --version
```

当前常用入口是 `omp`；其可执行文件来自用户级 bun 全局安装，与 nix-config 解耦。

## npm 登录与令牌

`~/.npmrc` 不由 home-manager 托管，也不进只读 store。`npm login`
把令牌写进这个本机文件，切换系统不会备份或覆盖它；在网页上创建的令牌可以用
`npm config set //registry.npmjs.org/:_authToken=<token>` 写入。

安装前缀不在该文件里，而在会话环境变量 `NPM_CONFIG_PREFIX` 中，所以删除 `~/.npmrc`
只会丢失登录令牌，不影响
`npm install -g`。该变量随登录进入会话环境，切换系统后要重新登录才会到达已经启动的终端。

回滚：还原 `home/base/core/npm.nix` 中本次改动后重新切换系统。

## 当前 OMP 模型

| 角色                 | 当前模型                        |
| -------------------- | ------------------------------- |
| `default`            | `openai/gpt-5.6-sol:max`        |
| `slow` / `plan`      | `deepseek/deepseek-v4-pro:max`  |
| `advisor` / `review` | `anthropic/claude-opus-5-5:max` |
| `smol`               | `deepseek/deepseek-flash:max`   |

角色配置在
`~/.omp/agent/config.yml`，只引用模板（`home/base/core/omp-models.yml.in`）中存在的 provider；2026-10-20 前的手写版（bailian
/ scitrace / ccsci 等）备份为 `config.yml.bak-20261020-manual` 与
`models.yml.bak-20261020-manual`。模型元数据以生成的 `~/.omp/agent/models.yml` 为准。

## Gemini provider（scitrace 中转）

`gemini` provider 指向 `https://sub.scitrace.cc`，`api` 为 `openai-responses`，用独立 API key（与
`openai`/`scitrace`/`sci-plus` 各自的 key 不同）。未绑定任何 `modelRoles`，按需用
`--model gemini/<id>` 显式调用。

中转 `/v1/models` 列出 18 个 gemini id，实测只有 10 个通道可用，已全部写入 catalog：

| 模型                                         | 说明                                   |
| -------------------------------------------- | -------------------------------------- |
| `gemini-3.1-pro-high` / `gemini-3.1-pro-low` | 当前该通道最强，thinking 档位 low/high |
| `gemini-3.7-flash-high/-medium/-low`         | flash 系列最新可用                     |
| `gemini-3.6-flash-high/-medium/-low/-tiered` | flash 次新                             |
| `gemini-3.1-flash-lite`                      | 轻量                                   |

另 8 个 id（`gemini-3.8-flash-high/-medium/-low`、`gemini-3-flash`、
`gemini-3.5-flash-lite`、`gemini-2.5-flash`、`gemini-2.5-flash-lite`、
`gemini-2.5-flash-thinking`）返回 503
`No available accounts ... (channel pricing restriction)`，属中转账号池无对应权限，不写入 catalog。

### 窗口实测（10 个模型全测）

catalog 里的 `contextWindow: 1048576` / `maxTokens: 65536` 不是抄官方规格，是实测值。

**输入上限 1048576，全部 10 个模型一致。** 构造约 1.05M
tokens 的输入逐个打过，每个模型都返回 400 并点名同一个数字：
`The input token count exceeds the maximum number of tokens allowed 1048576`。 `gemini-3.1-pro-high`
另测了 100K/300K/600K/900K 唯一输入，均 200。

**输出上限约 65532**，由 `gemini-3.1-pro-high`（407s）和
`gemini-3.6-flash-high`（776s）两个模型撞到，数值完全相同，说明是通道统一上限。其余 8 个模型无法用提示词逼到上限：它们在几百到 2 万 tokens 就自行收尾（要求数到 30000 或重复 20000 行时，输出反而比要求 4000 行时更短），属模型不愿长输出，不是容量限制。这 8 个的真实上限**未实测到**，但
`max_output_tokens: 65536` 对全部 10 个模型都返回 200，配置值有效。

三个坑：

- `max_output_tokens` 网关完全不校验：填 `1000000` 返回 200，填 `200` 也拦不住模型吐出 2285~15630
  tokens（10/10 全部超出）。该参数在这条中转上不能当预算控制手段，64K 上限只在生成过程中静默生效。
- 被 64K 截断时仍报 `status: "completed"` 且
  `incomplete_details: null`，调用方无法靠status 区分“正常收尾”和“截断”，只能看 `output_tokens`
  是否贴着 65532。
- usage 会把缓存命中算进 `input_tokens`：900K 那次报 `input_tokens: 1497626` （含
  `cached_tokens: 598001`）仍然成功，说明 1M 上限针对唯一输入，usage 数字不能当容量判据。

支持 text + image 输入、流式与工具调用（实测 `/v1/responses` 返回 `function_call`、
`/v1/chat/completions` 返回 `tool_calls`）。

回滚：删除 `~/.omp/agent/models.yml` 中 `gemini:` 整段即可，备份在
`~/.omp/agent/models.yml.bak-20261001-gemini`。

## 当前命令

| 命令 | 展开行为                                                 |
| ---- | -------------------------------------------------------- |
| `cy` | `codex --dangerously-bypass-approvals-and-sandbox`       |
| `oy` | 带 `OPENCODE_PERMISSION='{"*":"allow"}'` 运行 `opencode` |

`cy` 对应 Codex 的跳过审批和沙箱模式。`oy`
对应 OpenCode 的全允许权限配置，并会继续转发后面的参数，例如：

```nu
cy
cy "帮我检查这个仓库"
oy
oy run "帮我检查这个仓库"
```

这两个命令都适合只在可信工作区使用。

## AI 通道环境变量（alias-for-work.nushell）

本机 nushell 启动时会 `source /run/agenix/alias-for-work.nushell` （密文来自
`my-secrets/alias-for-work.nushell.age`，经 agenix 解密），向 shell 注入默认的 AI 通道环境变量：

- `OPENAI_API_KEY` / `OPENAI_BASE_URL`：scitrace 中转（`https://sub.scitrace.cc`），key 与
  `~/.omp/agent/models.yml` 的 openai provider 一致。
- 不设置任何 `ANTHROPIC_*` / `CLAUDE_CODE_*` 变量，也没有中转通道切换函数：这些变量会让 Claude
  Code 优先走 API key 认证并禁用 claude.ai connectors。Claude Code 只使用 `claude /login`
  的 claude.ai 账号。

修改这份密文需在 `my-secrets` 仓库解密、编辑并重新加密，再在目标机 `darwin-rebuild switch` /
`nixos-rebuild switch` 重新解密生效。

## 验证

```bash
nixfmt --check home/base/core/npm.nix home/base/core/shells/default.nix home/base/tui/dev-tools.nix home/base/tui/shell/default.nix
npm config get prefix # 应为 ~/.npm
npm whoami # 登录后应输出 npm 用户名
nu -c 'alias cy = codex --dangerously-bypass-approvals-and-sandbox; help aliases | where name == cy'
nu -c 'def --wrapped oy [...rest] { with-env { OPENCODE_PERMISSION: "{\"*\":\"allow\"}" } { print $env.OPENCODE_PERMISSION; print $rest } }; oy test'
omp --version
omp models deepseek
omp config get modelRoles --json
omp --model deepseek/deepseek-v4-pro --thinking low --no-tools --no-session -p "只输出 OK"
omp models gemini
omp --model gemini/gemini-3.1-pro-high --thinking low --no-tools --no-session -p "只输出 OK"
omp --model gemini/gemini-3.1-pro-high --thinking high --no-session -p "用 bash 跑 'echo gemini-tool-ok'，然后只输出命令的 stdout"
```
