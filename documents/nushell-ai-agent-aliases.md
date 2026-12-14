# Nushell AI Agent 快捷命令

AI Agent 统一使用 `omp`，通过用户级 bun 安装与更新。

配置入口：

- `home/base/core/npm.nix`：安装 `bun`（OMP 运行时，`cli.js` shebang 为 `#!/usr/bin/env bun`）与
  `pnpm`，并通过会话环境变量 `NPM_CONFIG_PREFIX` 把 `npm install -g` 的用户级安装前缀固定为
  `~/.npm`。
- **OMP（bun 全局安装）**：`bun install -g @oh-my-pi/pi-coding-agent`，与 nix-config 解耦。全局 bin 在
  `~/.cache/.bun/bin`；安装和更新到这个位置需要先设
  `BUN_INSTALL="$HOME/.cache/.bun"`，见“安装和更新”。
- `home/base/core/shells/default.nix` 和 `home/base/core/shells/config.nu`：把 `~/.npm/bin`、
  `~/.cache/.bun/bin`、`~/.local/bin` 加入 shell `PATH`。
- `home/base/tui/shell/default.nix`：加载 Nushell 补全、别名与模块。
- `~/.omp/agent/models.yml`：OMP 模型 catalog。由 nix-config 模板 `home/base/core/omp-models.yml.in`
  生成并软链接（key 经 my-secrets/agenix 注入；直接编辑可即时覆盖，`omp-sync-models`
  重置为模板版）。API-key provider 以模板为准：`sci-openai`、`scitrace`（Claude 系列）、`sci-plus`、
  `sci-pro-special`、`gemini`、`glm`、官方 `deepseek` 与 `newapi`；另有共享网关 `magpie`
  和官方 OAuth 显示名覆盖，详见 [omp 模型配置](./omp-models.md)。
- `~/.omp/agent/config.yml`：OMP 用户级角色配置（可写普通文件，曾由 home-manager `programs.omp`
  声明式接管，因 store 只读导致 omp 写 `.lock` 失败已解绑）。角色、`enabledModels` 与
  `modelProviderOrder` 由本机维护；当前已关闭 OMP 跨模型 fallback，网关路由独立管理。

## 安装和更新

OMP 使用官方推荐的 bun 全局安装，更新不经过 nix-config：

```bash
export BUN_INSTALL="$HOME/.cache/.bun"             # 全局 bin 在 ~/.cache/.bun/bin
bun install -g @oh-my-pi/pi-coding-agent           # 安装
bun install -g @oh-my-pi/pi-coding-agent@19.5.0    # 更新到指定版本
```

`bun` 本身由 `home/base/core/npm.nix` 安装；去掉它会让 `omp` 无法启动。全局安装只需在首次、
`~/.cache/.bun/bin/omp` 丢失或升级版本时执行。OMP 版本更新无需 `nix flake update omp` 或
`just local`。全局二进制位于 `~/.cache/.bun/bin/omp`，shell `PATH` 已含该目录（nushell `config.nu` /
bash `default.nix`）。

两点在 bun 1.4.4 上实测过（2026-12-11，Artemis）：不设 `BUN_INSTALL` 时 `bun install -g` 装到
`~/.bun`，那个目录不在 `PATH` 里，现有 `omp`
不会更新，经 SSH 非登录 shell 操作时尤其容易漏；`bun update -g @oh-my-pi/pi-coding-agent` 返回 “No
package.json, so nothing to update”，不能用来更新。

安装后应能看到：

```bash
omp --version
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

| 角色      | 本机配置记录                     |
| --------- | -------------------------------- |
| `default` | `newapi/deepseek-v4.1-flash:max` |
| `smol`    | `newapi/deepseek-v4.1-flash:low` |

角色配置在可写的 `~/.omp/agent/config.yml`，不随 Nix
rebuild 分发。上述为本机 NewAPI 配置记录；2026-11-27 三机 Coding Auto 验收快照、思考档与回退策略见
[omp 模型配置](./omp-models.md#角色与自动回退)。其他角色以各机实际配置为准，模板中的
`modelOverrides` 只覆盖模型能力与显示名。

## Gemini provider（scitrace 中转）

`gemini` provider 指向 `https://sub.scitrace.cc`，`api` 为 `openai-responses`，用独立 API key（与
`sci-openai`/`scitrace`/`sci-plus` 各自的 key 不同）。未绑定任何 `modelRoles`，按需用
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

直接运行 `omp`，也可传入任务：

```nu
omp
omp -p "帮我检查这个仓库"
```

## AI 通道环境变量（alias-for-work.nushell）

本机 nushell 启动时由 `home/base/core/shells/default.nix` 条件 `source`
`~/.secrets/alias-for-work.nushell`（软链指向 `/run/agenix/alias-for-work.nushell`，密文来自
`my-secrets/alias-for-work.nushell.age`，无密钥主机自动跳过），向 shell 注入默认的 AI 通道环境变量：

- `OPENAI_API_KEY` / `OPENAI_BASE_URL`：scitrace 中转（`https://sub.scitrace.cc`），key 与
  `~/.omp/agent/models.yml` 的 `sci-openai` provider 一致。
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
omp --version
omp models deepseek
omp config get modelRoles --json
omp --model deepseek/deepseek-v4-pro --thinking low --no-tools --no-session -p "只输出 OK"
omp models gemini
omp --model gemini/gemini-3.1-pro-high --thinking low --no-tools --no-session -p "只输出 OK"
omp --model gemini/gemini-3.1-pro-high --thinking high --no-session -p "用 bash 跑 'echo gemini-tool-ok'，然后只输出命令的 stdout"
```
