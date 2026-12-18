# Google AI Ultra 与 Antigravity 接入调研

2026-12-12 更新。起因是个人 Google 账号新订阅 Google AI
Ultra，想在本机用上 Antigravity 并从 OMP 统一调用，同时判断能否经 J1900 的 Magpie 网关共享额度。Athena 已完成通道 A 的登录；按用户后续要求，J1900 已完成
`agy-cli`
插件登录及纯文本请求验收（见“本机现状”）。来源以 Google 官方文档、条款、官方论坛答复和工具源码为准，新闻只作线索。标注 [推断] 的是据此得出的判断，[未验证] 的是没有找到一手依据的点。

## 结论

- **“官方允许 ACP、不允许反代”属实，条款在 2026-11-30 刚放宽。**
  [服务条款第 6 条](https://antigravity.google/terms/)
  现在明文允许：用 ACP 把官方 harness 包进第三方界面、从另一个 harness 把官方 CLI 当工具或子 agent 调用、headless 模式（`agy -p`）。明文禁止：在官方运行时之外直接使用 Antigravity 的权益或凭据（含 OAuth
  token）、把 harness 改作外部 agent 循环的原始模型代理、跨用户共享或池化额度。
- **违规只停 Antigravity。** 条款原文是 “suspension of your Antigravity access with an appeal path
  for re-enablement. This will have no impact on your broader Google account.” 申诉入口是
  <https://antigravity.google.com/appeal>。
- **反代仍然违规。**
  `*2api`、CLIProxyAPI 一类桥接、把 Antigravity 登录导入网关，本质都是凭据出运行时加原始模型代理。
- **Ultra 的额度没有官方认可的 Magpie 路径。**
  通道 A 绑定单个应用，Google 对试点明令禁止代理。能进 Magpie 的官方路径只有 Gemini API
  key（Ultra 附带每月云 credits）。Magpie 另有把 Antigravity 额度接成网关上游的插件路线（一条 ACP、一条伪终端驱动）：ACP 那条已被 12-09 的论坛答复点名归入禁止，条款放宽后仍有多起封号报告，见“Magpie 的结论”。
- **OMP 可以统一调用，但官方点名的只有通道 A。**
  2026-12-09 起 omp 在 Google 官方 7 款试点应用名单内（`google-ai-ultra`，模型级，仅 Gemini
  4）。走 Antigravity 额度的通道 B，官方许可的是把完整任务委派给原版 `agy`；OMP 内建的
  `antigravity-cli` 让 `agy`
  替 OMP 的循环当模型，按条款字面属于禁止的用法，Google 没有对它单独表态，OMP 仓库里有这条路的封号报告，所以不用。

## 官方政策边界

### 条款与 FAQ 现行原文

[条款第 6 条](https://antigravity.google/terms/)禁止三类行为：“(a) using entitlements or credentials
(such as OAuth tokens) provided by the Antigravity service directly within third-party software,
tools, or services outside the official Antigravity runtime; (b) modifying or bypassing the
Antigravity runtime, or repurposing the Antigravity harness to act as a raw model proxy for an
external agent loop or inference backend; or (c) sharing, pooling, or reselling individual
entitlements across multiple users.”

同一条随后写明许可范围：“running the unmodified Antigravity harness through its supported
interfaces—such as wrapping it with a third-party user interface (e.g., via agent client protocol),
calling it as a tool or subagent from another harness, using the Antigravity CLI in headless mode,
or configuring it through supported customization and extension mechanisms …—is permitted.”

[FAQ](https://antigravity.google/docs/faq/#can-i-use-antigravity-cli-headless-mode-from-another-harness-or-share-accounts)
对 headless 的现行答复是 “Yes, running the unmodified Antigravity CLI in headless mode
(`agy -p`)—including calling it as a tool or subagent from another harness—is permitted under our
Terms of Service.”

### 执法时间线

| 时间  | 事实                                                                                                                                                                                                       | 出处                                                                                                                                   |
| ----- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| 02-27 | 首波有官方记录的封禁，原因是 “use of 3rd party tools or proxies to access Antigravity resources and quotas”，同日开申诉                                                                                    | [Gemini CLI 公告](https://github.com/google-gemini/gemini-cli/discussions/20632)、[论坛置顶](https://discuss.ai.google.dev/t/131424/1) |
| 11-09 | 旧口径：外部 agent 即使只经原版 `agy -p`、不读令牌，也不支持，可能触发自动暂停                                                                                                                             | [论坛答复](https://discuss.ai.google.dev/t/199021/2)                                                                                   |
| 11-12 | 点名 `omp-antigravity-acp-provider`（当时的非官方 OMP 插件）：“we do not recommend installing or signing in through”，理由含把 ACP 包成 model provider、拦截 OAuth 回调                                    | [论坛答复](https://discuss.ai.google.dev/t/199753/2)                                                                                   |
| 11-30 | 条款更新，Antigravity 负责人公告 “allowing developers to call the AGY harness from other harnesses”，只影响 AGY 访问                                                                                       | [公告](https://x.com/_mohansolo/status/2127598572006744189)                                                                            |
| 12-08 | 重申 headless 及被其他 harness 调用允许，原始模型代理不允许；“we cannot share how automated detection scores specific traffic patterns”                                                                    | [论坛答复](https://discuss.ai.google.dev/t/210790/2)                                                                                   |
| 12-09 | 运行时外直调内部端点不允许；`agy acp` 不暴露额度窗口和重置时间                                                                                                                                             | [论坛答复](https://discuss.ai.google.dev/t/208545/2)                                                                                   |
| 12-09 | 论坛答复点名 OMP：“routing `OMP`'s model turns through a local gateway” 属于禁止的 “raw model proxy or model gateway”。允许的是把完整任务交给原版 `agy acp` 或 `agy -p` 当 subagent，或改用 Gemini API key | [论坛答复](https://discuss.ai.google.dev/t/208315/2)                                                                                   |

2026-11-29 有整个 Google 账号被停的个案，[Google 博客](https://blog.google/innovation-and-ai/technology/safety-security/google-account-suspensions-recovery-update/)
说明那是账号防滥用系统误判，“not the result of Antigravity or Gemini usage”。

### 仍有灰度的地方

- **论坛答复的效力有限。**
  上述答复发在 Google 官方论坛，答复者账号没有可独立核实的员工标识；关键许可以条款和 FAQ 为准。12-03 有人追问条款更新后是否改变对旧 OMP 插件的看法，截至查阅没有答复（[链接](https://discuss.ai.google.dev/t/199753/3)）。12-09 对 “OMP
  → Magpie → agy-cli” 的答复自带限定：“we cannot provide a formal legal review or endorse specific
  third-party tools”。
- **多账号自动轮换禁止。** 12-09 答复把 “automated multi-account rotation or token
  extraction” 归入禁止的池化行为（[链接](https://discuss.ai.google.dev/t/208456/2)）。
- **并行进程数、无人值守任务上限没有规定。** 条款和 ACP、headless 文档都没有给通用上限，也没有豁免。
- **额度查询。** 官方
  [`/usage` 文档](https://antigravity.google/docs/cli/commands/usage/#checking-usage-from-your-shell)
  为脚本提供 `agy usage --json`（`v1.5.22+`）；读 OAuth token 查额度仍然禁止，后台轮询频率没有说明。

## 三条通道

| 通道                                      | 用的额度                                                                   | 模型                                             | 官方态度                                                                          | 经 Magpie                  | 有效期               |
| ----------------------------------------- | -------------------------------------------------------------------------- | ------------------------------------------------ | --------------------------------------------------------------------------------- | -------------------------- | -------------------- |
| A. OMP `google-ai-ultra`                  | 试点独立月额度，七款应用共用一个池，数值未公开；不占 Antigravity 额度      | Gemini 4 Neon、Carbon、Hydrogen，3.5 Flash-Lite  | 点名允许，omp 在试点名单内                                                        | 不能                       | 试点到 2027-01-09    |
| B. 委派原版 `agy`：ACP 客户端或 `agy -p`  | Antigravity 额度：每 5 小时刷新，另有周上限；Ultra 是最高档                | Gemini 4 全系；Claude 5.5 只官方承诺给指定编辑器 | 整任务委派明文允许；OMP 内建 `antigravity-cli` 按条款字面属于禁止用法，有封号报告 | 插件路线被论坛答复点名禁止 | 长期，随条款         |
| C. Gemini API key 加 Ultra 月度云 credits | 按 API 计费，用 promotional credits 抵扣：Ultra 5x 每月 $40，20x 每月 $100 | Gemini API 全部模型                              | 允许，任意工具可用                                                                | 能                         | 每次发放 12 个月有效 |

### 通道 A：OMP 内建的 Google AI Ultra plan 登录

依据是 Google AI
Studio 的[试点指南](https://aistudio.google.com/docs/google-ai-plan-in-other-apps)和 12-09 的[官方公告](https://blog.google/innovation-and-ai/technology/developers-tools/google-ai-ultra-eligible-coding-agents/)。

- **名单**：Amp、fx（Vercel）、Hermes Agent、omp、OpenClaw、OpenCode、Pi。指南写明 “Using unlisted
  apps, unofficial plugins, or proxies violates our Terms of Service and may result in permanent
  loss of access to this feature.”
- **凭据独立**：试点给每款应用自己的授权和 token，与 Antigravity 登录 “do not share credentials or
  quota”。即使在名单应用里复用 Antigravity OAuth 也违规。
- **条件**：个人 `@gmail.com`
  账号的 Ultra 直接订阅者或付款的家庭计划管理者；年龄 18+ 已验证；所在地区须同时支持 Ultra 和 Gemini
  API。
- **设备绑定**：Google 把会话绑定到发起设置的机器，复制凭据文件到别的机器无效；授权每 7 天续一次。SSH 场景要在远端执行登录命令并转发回调端口，或把本机浏览器得到的回调 URL 粘回远端终端。
- **数据条款**：请求适用 Gemini API Unpaid Services
  Terms，Google 可用提示词和代码改进产品，人工审阅者可能读到；官方建议保密代码改用付费 API key。
- **限制**：不支持服务端 Deep Research、File Search、图像生成和 TTS。

OMP 侧（[v19.5.0 目录规则](https://github.com/can1357/oh-my-pi/blob/v19.5.0/packages/catalog/src/compat/rules/providers/google-ai-ultra.kdl)、[登录规则](https://github.com/can1357/oh-my-pi/blob/v19.5.0/packages/catalog/src/compat/rules/auth/google-ai-ultra.kdl)）：

- `19.4.10`（2026-12-09）起提供，`/login` 里显示 “Sign in with Google (AI
  Ultra)”。对应的命令行形式是 `omp login google-ai-ultra` [推断]；2026-12-11 本机已登录成功。
- 模型即表中四款，上下文 1,048,576，输出上限 65,536。目录配置里 `web_search`
  的 Google 搜索接地走 3.5 Flash-Lite；官方指南写明试点不支持 `google_search`
  grounding，这类请求返回 `400`、`403` 或零额度的 `429`。
- 登录是 loopback PKCE，刷新 token 绑定本机持有的 DPoP 密钥，所以凭据无法搬到 J1900 给网关用。
- Google 可以在服务端关闭 omp 的 OAuth 客户端，届时请求返回 403。

### 通道 B：ACP 驱动官方 `agy`

条款许可的是委派行为本身：由原版 `agy`
保管凭据，被 ACP 客户端或 headless 调用。下面先列官方对这种委派的规定，再列 OMP 内建实现与之不同的地方。

三条链路里，说 ACP 的是不同的程序：

- Zed ─ACP→ `agy acp`：链路里没有 OMP，agy 自己干活，Google 明确支持。
- OMP 内置 `antigravity-cli` ─ACP→ `agy acp`：OMP 说 ACP，agy 给 OMP 的循环当模型。
- OMP ─HTTP 模型请求→ Magpie 的 `agy-cli` 插件 ─ACP→
  `agy acp`：OMP 不说 ACP，说 ACP 的是插件，见“Magpie 的结论”。

`OMP → agy -p` 是 headless CLI 调用，不是 ACP；它是 FAQ 明确许可的任务委派。

官方依据：[Other editors (ACP)](https://antigravity.google/docs/ide/extensions/acp/) 写明 “Any ACP
client can launch Antigravity
CLI.”，[试点指南](https://aistudio.google.com/docs/google-ai-plan-in-other-apps#how-this-relates-to-google-antigravity)
把 ACP 和 headless 列为 Antigravity 的官方集成。

- **额度与模型**：[Plans](https://antigravity.google/docs/plans/) 给 Ultra 的是 “The highest, most
  generous quota, refreshed every five hours” 和 “Full access to frontier Gemini models and
  third-party partner
  models”。[5 月公告](https://antigravity.google/blog/changes-to-antigravity-plans/)
  给出相对量：$100 Ultra 是 $20 Pro 的 5 倍 token 限额，$200 Ultra 是 20 倍。
- **Claude 的可用范围**：ACP 文档写 “Gemini models are available in every client. Third-party models
  are only offered to JetBrains IDEs (including JetBrains Air), Android Studio, Android Performance
  Analyzer, Zed, and Xcode.” Zed 是名单里的客户端，在它的 `settings.json` 注册 `agy acp` 即可。

OMP 的 `antigravity-cli`
provider（[provider 源码](https://github.com/can1357/oh-my-pi/tree/v19.5.0/packages/ai/src/providers/antigravity-cli)、[目录规则](https://github.com/can1357/oh-my-pi/blob/v19.5.0/packages/catalog/src/compat/rules/providers/antigravity-cli.kdl)）：

- `18.20.2`（2026-11-14）起提供，名称 “Antigravity CLI (Gemini, Claude, GPT-OSS)”。推理始终经本机
  `agy acp`
  子进程，OMP 是 ACP 客户端，并把自己的工具以 MCP 工具形式交给 agy 调用，工具结果在下一步流式调用时回填。
- 目录按 `agy acp 1.5.12` 的名单写入：Gemini 4 Carbon（默认）、Neon、Hydrogen、Argon，Gemini 3.8
  Flash，Nano Banana 3（生图），Claude Opus 5.5、Sonnet 5.5，GPT-OSS 120B。实际名单随账号变化。
- 登录执行 `/login antigravity-cli`。OMP 运行官方的
  `agy acp --login`，用户在浏览器登录后把授权码粘回 OMP；随后 OMP 把导出的 OAuth
  grant 存进自己的加密凭据库，推理时再写回 `~/.omp/antigravity-cli/` 下的隔离目录，刷新也由 OMP 直连
  `oauth2.googleapis.com` 完成。
- `agy` 二进制默认由 OMP 从 Google 的发布清单下载并校验 SHA-512，放在
  `~/.omp/antigravity-cli/bin/<版本>/`，每天检查更新；设置环境变量 `PI_AGY_PATH`
  可改用自备的二进制。NixOS 上下载的是 glibc 动态链接程序，需要 nix-ld。

风险自评 [推断]：这种用法有两种读法，Google 没有说明哪种适用。一是条款允许的 “wrapping it with a
third-party user interface (e.g., via agent client protocol)”，Google 自己也把 T3
Code 这类经 ACP 使用 Antigravity 额度的应用列为受支持。二是条款第 6 条 (b) 禁止的 “raw model proxy
for an external agent loop or inference
backend”。OMP 的实现在字面上落入后一种：它给 agy 装了一个自定义 agent
`bridge`（`tools: []`、`excludeDefaultComponents: true`，见 v19.5.0 的 `agent.md`），启动参数带
`--dangerously-skip-permissions`。系统提示和工作区工具（读写文件、跑命令）由 OMP 提供；agy 仍执行内置的控制工具，生图也走内置工具。下一步做什么由 agy 决定，也就是替 OMP 的循环当模型。此外 OMP 实现把 OAuth
grant 导出到官方运行时之外并自行刷新，贴近第 6 条 (a)。OMP 自己的登录提示也写着 “its guidance on
third-party coding agents is inconsistent”。想避开这些，就让 `agy`
自己保管凭据并保留自己的工具，OMP 只把 `agy -p`
当普通命令调用，把完整任务交给它；这是 FAQ 逐字允许的委派，代价是要自己写一层薄封装，也没有 OMP 原生的模型选择。

### 通道 C：Gemini API key 加 Ultra 月度云 credits

依据是 AI Studio 的
[Google AI plans](https://aistudio.google.com/docs/google-ai-plans)。Ultra 可在 AI
Studio 认领每月 Google Cloud promotional credits，用于付费 Gemini API key，“in Playground, Build
mode, external applications, and other Google Cloud services”。

- 金额：Ultra 5x 每月 $40，Ultra
  20x 每月 $100；每笔发放 12 个月内有效，只发给主订阅者，只能绑定一个 Cloud Billing 账号。
- 前提：开通 Cloud
  Billing；Prepay 账户需先充不低于 $5 的余额。可以给项目设月度支出上限，防止 credits 用完后继续扣费。
- 接入：J1900 执行 `magpie provider add google <key>`，各客户端执行
  `omp models refresh magpie`；Magpie 0.1.1846 起的 CLI 预设里已有
  `google`。试点结束或额度用尽后，这是第三方工具继续用 Ultra 权益的官方路径。
- 这条通道的请求适用付费条款，不属于 Antigravity 条款约束的范围。

### 不要做的事

- 使用旧版 OMP 里的 `google-antigravity` provider：它直接拿 Antigravity
  OAuth 当模型后端。删除之前它曾默认暂停，18.18.7 起登录入口标注 “at your own
  risk”；apollo 的 18.13.1 更旧，没有这句标注。上游在 2026-11-27 的[提交 8203466](https://github.com/can1357/oh-my-pi/commit/8203466db6ec36cee667f11a8e77c0d7b47d7ccb)
  中删除了它和 `google-gemini-cli` 传输；19.5.0 的 `/login` 里，Google 相关的订阅入口只剩 “Sign in
  with Google (AI Ultra)” 和 “Antigravity CLI (Gemini, Claude, GPT-OSS)” 两个。
- 使用 Magpie 内置的 `antigravity` 订阅通道，即 J1900 的 0.1.4492 上的
  `magpie accounts add antigravity` 和 `accounts import antigravity`：它直接用登录凭据调 Code
  Assist。`pi-antigravity` 一类插件同理。
- 把 `google-ai-ultra` 的凭据复制到别的机器，或经网关、代理转发它的请求。
- 多账号自动轮换。
- 期待 `google-gemini-cli` provider：Gemini
  CLI 自 2026-06-18 起不再为个人 Pro、Ultra 提供服务（[公告](https://developers.googleblog.com/an-important-update-transitioning-gemini-cli-to-antigravity-cli/)）。

## Magpie 的结论

**Magpie 本体不是 ACP。** 它是 HTTP 模型网关。源码里给 Zed、JetBrains 写的 “Magpie” ACP
agent，其实是 OpenCode 的 `opencode acp`
跑在 Magpie 的 provider 上（`internal/agent/air.go`）。核心代码里唯一与 `agy acp`
有关的是 2026-12-01 加入的
`internal/provider/agy_acp.go`，它只负责识别并结束别的客户端（如 Orca）启动的 `agy acp`
进程、读取其日志，用于切换账号，不是 Magpie 的传输方式。

**接 Antigravity 靠的是三条路，只有一条是 ACP。**

| 路线                       | 机制                                                                                                  | J1900 的 0.1.4492                                                                               | 性质                                                                                            |
| -------------------------- | ----------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| 内置 `antigravity` 订阅    | Magpie 读取并刷新登录凭据，直连 Code Assist API                                                       | 可用                                                                                            | 凭据出运行时，条款明文禁止                                                                      |
| `agy-cli` 插件（11-07 起） | 把请求转成 ACP 消息交给本机官方 `agy acp`，客户端工具经 MCP 交给 agy；模型请求和额度查询都由 agy 发出 | 2026-12-12 已在 0.1.4492 上完成插件 0.1.251 登录、agy 1.5.29 下载和纯文本请求验收；工具调用未测 | 是 ACP，但用途正是条款第 6 条 (b) 写的 “external agent loop or inference backend”；是否执法未知 |
| `agy-tui` 插件             | 在伪终端里启动真实的 agy TUI，像人一样粘贴对话，从 agy 的会话记录读回答                               | 不可用，需 Magpie ≥ 0.1.5538                                                                    | 不是 ACP，也不在 Google 列出的受支持接口内；同样是把 agy 当外部 agent 循环的后端                |

- **`agy-cli` 插件实现的是 ACP 客户端。** 源码 `packages/agy-cli/index.mjs` 通过 `agy acp`
  的 stdin 和 stdout 收发 JSON-RPC，用到
  `initialize`（`protocolVersion: 1`）、`session/new`、`session/prompt`、`session/set_config_option`、`session/request_permission`、`session/cancel`、`session/close`、`session/resume`；握手里的
  `clientInfo` 是自己的包名 `opencode-agy-cli-auth`，不冒充编辑器。启动参数里的 `--ide-mcp-port`
  是让 agy 连接插件工具桥（MCP）的端口，不是 ACP 的传输通道。工具上它默认把文件和命令交给调用方：收到
  `session/request_permission` 时放行调用方经 MCP 提供的 `mcp_ide-tools_*`
  工具，Orchestrator 模式另放行计划工具，其余原生工具（shell、文件修改、提问、浏览器）拒绝，并用 PreToolUse 钩子再拦一道；设置
  `AGY_BRIDGE_ALLOW_AGY_TOOLS=1` 可以放开。它默认给 agy 加
  `--disable-telemetry`。npm 上没有这个包；2026-12-10 起 Magpie 作者只向新用户推荐
  `agy-tui`，`agy-cli` 保留给已有用户。
- **插件并非不接触凭据。**
  它不做的只是用 token 调模型或额度接口、以及自行续期。按 README，插件会保留一份 agy 登录的副本，放在
  `~/.local/state/magpie-agy-bridge/accounts/` 下的独立 agy
  home 里；登录信息缺邮箱时，插件会用 agy 存的 access
  token 向 Google 的 userinfo 接口请求一次，只读邮箱。作为对比，OMP 内建通道会把 OAuth
  grant 导出到 OMP 自己的凭据库并自行刷新。
- **Magpie 自己把它标成有封号风险。** `agy-cli` 和 `agy-tui`
  首次登录前都要求确认：“Google 可能封禁经其他 Agent 使用的 Antigravity 账号。请用丢了也不心疼的账号。” 依据是 2026-11-27 的提交记录：有人用
  `agy-cli` 接 Claude Code，账号因违反条款被停，Codex 和 Magpie
  CLI 也有同样报告，多在启用后一小时内。
- **条款放宽后仍有经 Magpie `agy-cli` 的封号报告。** 下面具名 `agy-cli` 的案例都记录了 403 “This
  service has been disabled in this account for violation of Terms of
  Service”。维护者逐条记录了用户报告，同时说明看不出触发原因，不能确认是插件导致（[#1943](https://github.com/magpie-community/plugins/issues/1943)、[#1824](https://github.com/magpie-community/plugins/issues/1824)）。
  - 12-01：经 “Antigravity (local agy
    CLI)” 使用本机 agy 时收到 403（[#1800](https://github.com/magpie-community/plugins/issues/1800)）。
  - 12-02：两个账号当天先后被停，前一天跑过多轮长会话；主账号同机还在 Antigravity Desktop
    App 原生登录（#1824）。
  - 12-03 起：三年老账号，日区正价 AI
    Pro；两个账号轮换、当天自动写代码约 6 小时，第二个被停，全程只开一个对话（#1943）。
  - 12-04：单账号、默认设置，用一次（约 27% 额度）后隔天被停，12-06 解封；另一人两个 Pro 账号同时被停，同人的正价 Ultra 暂时正常（#1943）。
  - 12-07：Ultra 家庭组账号，只在 Magpie 里把 `agy-cli` 接给 DeepSeek
    Harness，稳定一个月后在任务中被停（#1943）。

  条款变更前也有一例：11-26，前端是 pi（OMP 的上游），单人局域网网关模式，用了一周被停（[#1563](https://github.com/magpie-community/plugins/issues/1563)）。放宽后的报告里，前端写明的是 DeepSeek
  Harness、Claude
  Desktop，不少没写前端；没有找到前端是 OMP 的具名案例。另有 12-10 的官方论坛帖：Google AI
  Pro 用户自述 “flagged after I used a MagPie plugin that connects via the ACP
  protocol”，只说访问受限，没有贴报错，也没有写明是哪个插件（[链接](https://discuss.ai.google.dev/t/211731)）。OMP 不经 Magpie、用内置
  `antigravity-cli`
  的封号有单独记录：11-15、11-17 各一帖（[#19343](https://github.com/can1357/oh-my-pi/issues/19343)、[#19526](https://github.com/can1357/oh-my-pi/issues/19526)），12-07 一例 Windows 上 19.4.9 的报告（[#21519](https://github.com/can1357/oh-my-pi/issues/21519)）。

- **按条款字面和论坛答复，这属于被禁止的用法。**
  判断的依据不是 agy 能不能跑自己的工具，而是它被包装成了对外的模型接口。插件 README 自述 “Turn the
  local Antigravity CLI (`agy`) into a model provider inside Magpie”：把 Anthropic
  Messages 请求转成 ACP，再把输出转回模型流，调用方跑自己的循环，文件和命令默认由调用方执行。这正是第 6 条 (b) 写的 “raw
  model proxy for an external agent loop or inference
  backend”。12-02 有人向 Google 官方论坛描述了同一套组合（OMP 跑循环，Magpie 的 Antigravity (local
  agy CLI) 插件翻译成 ACP，工具经 MCP），12-09 的答复把它归入禁止一类：“raw model proxy or model
  gateway to drive an external coding-agent loop (such as routing `OMP`'s model turns through a
  local gateway)”。答复给出的合规做法有两种：把完整任务交给原版 `agy acp` 或 `agy -p`
  当 subagent；或者改用 Gemini API key（[链接](https://discuss.ai.google.dev/t/208315/2)）。
- **Google 能看到什么。**
  每次模型请求都经过 Google 的服务器，提示词里带着调用方的系统提示和工具定义；工作区工具的调用是指向
  `mcp_ide-tools_*` 的 MCP 调用，agy 的内置控制工具和计划工具除外。
  - **请求现象，来自插件维护者的报告**：`packages/agy-cli/cloak.mjs`
    记录，系统提示里含有某些其他 agent 身份行的请求会得到 429 “Resource has been
    exhausted”，把同一提示词里的这些行改写后可以通过；记录的时间从 11-14 到 12-02，涉及 Claude
    Code、Codex CLI、Hermes Agent、OpenCode、pi、DeepSeek
    Harness、WorkBuddy 等的身份行。插件为此在发送前改写这些行。
  - **只在本机验证过的**：ACP 握手里的 `clientInfo` 是
    `opencode-agy-cli-auth`，这只说明插件把名字告诉了本机的 agy，是否上送 Google 没有证据。插件默认给 agy 加
    `--disable-telemetry`。
  - **没有公开的账号判定**：Google 按什么标准停用账号没有公开，论坛答复是 “we cannot share how
    automated detection scores specific traffic
    patterns”。上面的 429 现象不能推出 Google 已识别 Magpie，也不能当作 11-27 那些封号的依据。
- artemis 桌面端已设 `noAccountDiscovery: true`，保持不变，避免它自动读取本机 `agy` 的登录。
- **反方向可行但与 Ultra 无关。** Magpie 能让 `agy`
  从网关取模型（`magpie agy <model>`，会往 shell 配置写入同名函数），不消耗 Ultra 额度；`agy`
  的自定义端点只支持 Gemini 兼容的 API key 模式，J1900 版 Magpie 是否提供该格式 [未验证]。

## 版本与打包快照

### Google 侧

| 产品                   | 最新版 | 日期       | 出处                                                     |
| ---------------------- | ------ | ---------- | -------------------------------------------------------- |
| Antigravity App（2.0） | 2.39.0 | 2026-12-08 | [Changelog](https://antigravity.google/docs/changelog/)  |
| Antigravity IDE        | 2.10.0 | 2026-12-04 | 同上                                                     |
| Antigravity CLI `agy`  | 1.5.29 | 2026-12-11 | [Releases](https://antigravity.google/releases/?tab=cli) |

App 与 IDE 是两个独立产品，可并装；CLI 设置在
`~/.gemini/antigravity-cli/settings.json`。关闭 CLI 自更新用 `AGY_CLI_DISABLE_AUTO_UPDATE=true`。

### OMP 侧

| 通道              | 需要的 OMP 版本 | 引入版本与日期      |
| ----------------- | --------------- | ------------------- |
| `google-ai-ultra` | ≥ 19.4.10       | 19.4.10，2026-12-09 |
| `antigravity-cli` | ≥ 18.20.2       | 18.20.2，2026-11-14 |

### Nix 侧

包都标记 `unfree`。版本以各机 `flake.lock` 为准，下表是本仓库锁定值与上游当日的对比。

| 来源                                                                    | IDE 2.x | App 2.x | CLI `agy` | Home Manager 模块                                                  |
| ----------------------------------------------------------------------- | ------- | ------- | --------- | ------------------------------------------------------------------ |
| 本仓库 `nixpkgs`（`8ce4ef6c`，2026-09）                                 | 无      | 无      | 1.1.24    | 锁定的 home-manager 里没有 antigravity 模块                        |
| 本仓库 `nixpkgs-darwin`、`nixpkgs_2`（2026-11-13）                      | 2.6.0   | 2.29.0  | 1.5.6     | 同上                                                               |
| nixpkgs master（2026-12-11）                                            | 2.9.0   | 2.38.0  | 1.5.29    | `programs.antigravity` 管 IDE，`programs.antigravity-cli` 管 `agy` |
| [jacopone/antigravity-nix](https://github.com/jacopone/antigravity-nix) | 2.10.0  | 2.39.0  | 1.5.28    | 自带；GUI 默认 FHS 加 bubblewrap，CLI 带终端沙箱适配               |
| [Hy4ri/antigravity-flake](https://github.com/Hy4ri/antigravity-flake)   | 2.10.0  | 2.39.0  | 1.5.29    | 自带，另含 Python SDK                                              |
| Homebrew cask（macOS）                                                  | 2.10.0  | 2.39.0  | 1.5.29    | nix-darwin 可用 `homebrew.casks` 声明                              |

- OMP 的目录按 `agy` 1.5.12 之后的名单编写，1.1.24 太旧。要用 Nix 固定
  `agy`，需要升级 nixpkgs、加 overlay，或改用社区 flake。
- 独立 IDE 会自行下载 agent 后端 `~/.gemini/bin/agy`，普通 NixOS 缺通用 ELF
  loader 时 agent 起不来（[nixpkgs #589441](https://github.com/NixOS/nixpkgs/pull/589441) 未合并）。
- Antigravity App 2.33+ 可经 OpenSSH 连接 glibc Linux 主机，远端需 glibc ≥
  2.26；在 NixOS 上 [未验证]。

## 本机现状

| 机器    | OMP                                                                                           | `agy`  | nix-ld | 已有数据                                                         |
| ------- | --------------------------------------------------------------------------------------------- | ------ | ------ | ---------------------------------------------------------------- |
| athena  | 19.5.0，`~/.cache/.bun/bin/omp` 是编译后的单文件，今天 19:49 自更新；bun 全局清单仍写 18.20.3 | 1.5.28 | 有     | `~/.gemini/antigravity-cli/settings.json` 有启动器写入的沙箱规则 |
| apollo  | 19.5.0，bun 软链，2026-12-11 由 18.13.1 升级；尚未登录试点                                    | 1.5.28 | 有     | `~/.config/Antigravity` 残留                                     |
| artemis | 19.5.0，bun 软链，2026-12-11 由 19.4.4 升级；尚未登录试点                                     | 1.5.28 | 不适用 | 无                                                               |

- J1900 的 Magpie `0.1.6280` 因账号风险已通过
  `magpie plugin off @magpie-community/opencode-agy-cli-auth` 停用插件，保留安装和登录数据。
  网关不再提供 `agy-cli/*`。独立的 `gemini-2` 通道不受影响。仅在重新评估账号风险后考虑用
  `magpie plugin on @magpie-community/opencode-agy-cli-auth` 恢复。
- athena 的 OMP 二进制含 `google-ai-ultra` 和 `antigravity-cli` 两个 provider。2026-12-11 起，本机
  `enabledModels` 和 `modelProviderOrder` 已加入 `google-ai-ultra`（写法见
  [omp 模型配置](./omp-models.md)），当天完成登录，`omp models google-ai-ultra`
  列出 4 个模型：`gemini-4-neon`、`gemini-4-hydrogen`、`gemini-4-carbon` 的纯文本请求都返回
  `ok`，带 bash 工具调用的请求和一次联网查询请求也通过；`gemini-3.5-flash-lite` 返回
  `404 … not supported by any configured account in this group`。`antigravity-cli` 不在白名单里。
- athena 的默认网关是 J1900 上的 `proxy-gw`（`192.168.100.253`，mihomo）。
  `generativelanguage.googleapis.com`、`aistudio.google.com` 和 agy 的
  `daily-cloudcode-pa.googleapis.com` 命中 `GEOSITE,google-gemini`，走 `🤖 AI服务`。
  该组只含十二个通过 agy 实测的精确节点，其中七条是澳洲家里的线路，当前选择日本 AWS06。
  `accounts.google.com` 等命中 `GEOSITE,google` 或 `GEOIP,google`，走 `🇬 谷歌服务`。
  控制接口位于容器网络命名空间，局域网内访问 `http://192.168.100.253:9090`；
  J1900 主机的 `192.168.100.3:9090` 不通。查询 `/proxies` 看分组选择，查询 `/connections`
  看实时连接命中的规则和节点链。
- apollo、artemis 升级到 19.5.0 后都含 `google-ai-ultra` 和 `antigravity-cli`
  两个 provider，两台的本机白名单也已加入 `google-ai-ultra`，尚未登录；`antigravity-cli`
  不在白名单里。
- 两台 NixOS 的 `/lib64/ld-linux-x86-64.so.2` 由 nix-ld 提供，OMP 托管下载的 `agy`
  [推断] 可以直接运行。
- apollo 的 `~/.omp` 在 ext4 根文件系统上，与现有 OMP 会话放在一起，新增的 `~/.omp/antigravity-cli`
  不需要额外声明；`~/.gemini` 已在 `hosts/_shared/preservation.nix` 的保留清单内。

## 落地顺序

1. **athena 走通道 A，2026-12-11 已完成。** 不改 Nix：在 OMP 里执行 `/login`，选 “Sign in with
   Google (AI Ultra)”。本机 `~/.omp/agent/config.yml` 的白名单已加好（`enabledModels` 含
   `google-ai-ultra/*`，`modelProviderOrder` 含 `google-ai-ultra`）。登录后 `omp models`
   列出 4 个模型，其中 3 个 Gemini 4 系模型的纯文本请求通过，见上。默认角色和其他 provider 不动。
2. **OMP 内建的通道 B 尚未启用。** `antigravity-cli` 尚未加入 OMP 白名单。J1900 的 Magpie `agy-cli`
   插件已停用，风险判断见通道 B 和“Magpie 的结论”。整任务委派方式为
   `agy -p`，现成接法见“未验证项”。
3. **apollo、artemis 跟进。**
   两台的 OMP 已于 2026-12-11 升级到 19.5.0，本机白名单已加好；剩下各自在 OMP 里执行一次
   `/login`，选 “Sign in with Google (AI Ultra)”，凭据不复制。
4. **Magpie 的 API key 接入见通道 C。** 在 AI Studio 认领 credits，把 API key 加到 J1900。
5. **桌面端用 Orca。** Orca 与 `agy` 1.5.28 已在三台机器生效，配置与登录步骤见
   [Orca 桌面应用](./orca.md)。Orca 的聊天界面经 `agy acp`
   驱动原版 harness，是条款写明允许的形态。Antigravity
   App 与 IDE 未安装；想要 Claude 也可以在 Zed 里注册 `agy acp`。

模板 `home/base/core/omp-models.yml.in` 不需要新增 provider：通道 A 是 OMP 内置的 OAuth
provider，凭据归 OMP 登录流程，不进 `omp-keys.age`。Athena 的落地记录在 `documents/omp-models.md`
和当月变更记录。J1900 的插件登录及 AI 出口白名单记录在“本机现状”和网络文档中。

## 未验证项

- 通道 A 的月额度数值，以及试点在 2027-01-09 之后是否延续。
- Nix 打包的 `agy` 1.5.28 在两台 NixOS 上能启动 ACP（未登录时 `initialize`
  通过）；登录后的终端沙箱是否正常尚未验证。
- OMP `antigravity-cli` 在 Ultra 账号上能否选到 Claude，取决于账号实际公布的名单。
- Antigravity App 经 SSH 连接 NixOS 主机。
- 出口地区：Antigravity 的可用地区含香港、澳门，不含中国大陆；Gemini
  API 的可用地区不含中国大陆、香港、澳门。通道 A 要求两者都支持，登录前需确认出口。
- 封号的触发条件：放宽后的报告只有现象，Google 没有说明原因；前端为 OMP 的具名案例没有找到。
- OMP 把原版 `agy -p` 或 `agy acp` 当 subagent 委派完整任务，是否已有现成接法。
- Magpie 0.1.4492 与 `agy-cli` 0.1.251 的工具调用及全部目录模型是否可用；目前只验收
  `gemini-4-carbon` 纯文本请求。插件以 `@latest`
  规格安装，Magpie 保存本地 tarball 后作为依赖加载，npm registry 直接查询该包返回 404。

## 来源

- [Google Antigravity 服务条款](https://antigravity.google/terms/)
- [Antigravity FAQ](https://antigravity.google/docs/faq/)
- [Other editors (ACP)](https://antigravity.google/docs/ide/extensions/acp/)、[Agent Client Protocol (ACP)](https://antigravity.google/docs/cli/acp/)、[Headless mode](https://antigravity.google/docs/cli/headless/)、[CLI reference](https://antigravity.google/docs/cli/reference/)
- [Plans](https://antigravity.google/docs/plans/)、[Changes to Antigravity plans](https://antigravity.google/blog/changes-to-antigravity-plans/)
- [在合资格 coding agent 中使用 Google AI Ultra](https://aistudio.google.com/docs/google-ai-plan-in-other-apps)、[Google AI plans 与 API credits](https://aistudio.google.com/docs/google-ai-plans)、[Gemini API 可用地区](https://aistudio.google.com/docs/available-regions)
- oh-my-pi v19.5.0：`google-ai-ultra` 与 `antigravity-cli`
  的目录和登录规则（文内链接）、[CHANGELOG](https://github.com/can1357/oh-my-pi/blob/main/packages/coding-agent/CHANGELOG.md)
- [yetone/magpie 文档](https://github.com/yetone/magpie/blob/main/docs/reference.md)（2026-12-11 的 main 分支，v0.1.6207）
- 封号报告：Magpie 插件
  [#1563](https://github.com/magpie-community/plugins/issues/1563)、[#1800](https://github.com/magpie-community/plugins/issues/1800)、[#1824](https://github.com/magpie-community/plugins/issues/1824)、[#1943](https://github.com/magpie-community/plugins/issues/1943)；官方论坛
  [OMP → Magpie 的提问与 12-09 答复](https://discuss.ai.google.dev/t/208315)、[MagPie ACP Plugin（12-10）](https://discuss.ai.google.dev/t/211731)、[自写 OpenCode 插件经 agy acp（12-08）](https://discuss.ai.google.dev/t/210892)、[Ultra 家庭组（12-10）](https://discuss.ai.google.dev/t/211774)；oh-my-pi
  [#19343](https://github.com/can1357/oh-my-pi/issues/19343)、[#19526](https://github.com/can1357/oh-my-pi/issues/19526)、[#21519](https://github.com/can1357/oh-my-pi/issues/21519)
- Magpie 源码与提交：[agy_acp.go 所在提交（12-01）](https://github.com/yetone/magpie/commit/009fbc2f)、[agy-cli 风险提示（11-27）](https://github.com/yetone/magpie/commit/3b3eecd1)、[只向新用户推荐 agy-tui（12-10）](https://github.com/yetone/magpie/commit/ededd3bb)、[TUI driving](https://github.com/yetone/magpie/blob/main/docs/subsystems/tui-driving.md)
- [agy-cli 的 cloak.mjs](https://github.com/magpie-community/plugins/blob/main/packages/agy-cli/cloak.mjs)：插件维护者记录的、会触发 429 的其他 agent 身份行
- oh-my-pi
  [提交 8203466](https://github.com/can1357/oh-my-pi/commit/8203466db6ec36cee667f11a8e77c0d7b47d7ccb)：删除
  `google-antigravity` provider
- 社区插件：[agy-cli README](https://github.com/magpie-community/plugins/blob/main/packages/agy-cli/README.en.md)、[agy-tui README](https://github.com/magpie-community/plugins/blob/main/packages/agy-tui/README.en.md)
- [Google Antigravity CLI Releases](https://github.com/google-antigravity/antigravity-cli/releases)、[Home Manager `programs.antigravity-cli`](https://nix-community.github.io/home-manager/options/home-manager/programs/antigravity-cli.html)
