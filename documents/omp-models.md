# omp 模型配置（models.yml）管理

本文档说明 `~/.omp/agent/models.yml` 的生成与管理机制。

## 架构

`models.yml` 是三部分合成的产物，由 nix-config 与 my-secrets 两个仓库协同管理：

| 位置                                          | 内容                                                                                             | 是否含明文 key |
| --------------------------------------------- | ------------------------------------------------------------------------------------------------ | -------------- |
| `nix-config/home/base/core/omp-models.yml.in` | API-key provider / 模型定义及官方 OAuth 模型显示名覆盖，key 处为占位符（`@SCI_OPENAI_KEY@` 等）  | 否             |
| `my-secrets/omp-keys.age`                     | 8 个上游 API key 与 1 个 Magpie 网关 key 的 age 加密包（recipients 见 `my-secrets/secrets.nix`） | 否（密文）     |
| `~/.omp/agent/models.yml`                     | 上面两处合成后的实际配置（symlink → `.models.generated.yml`）                                    | 是（仅本机）   |

**生成链路：**

```
nix-config 模板(占位符) ──▶ Nix store（只读）
my-secrets/omp-keys.age ──agenix──▶ /run/agenix/omp-keys（本机解密）
        ↓ home.activation.ompModels（home/base/core/omp.nix）
~/.omp/agent/.models.generated.yml  ←─ symlink ── models.yml
```

## 使用方式

- **直接手改**：编辑 `~/.omp/agent/models.yml` 后，新启动的 omp 会话读取新配置，无需
  `just local`。重建系统不会覆盖已有软链接指向的配置（B 模式）。
- **从模板重置**（覆盖手改）：运行 `omp-sync-models`；该命令使用当前系统已部署的 Nix
  store 模板，不会直接读取仓库工作区。修改仓库模板后，需部署更新，才能让此命令使用新模板。
- **把改动同步到全平台**：将手改增量合并回
  `home/base/core/omp-models.yml.in`，提交并推送 nix-config；其他机器更新 flake 后在本地运行
  `omp-sync-models`（首次生成）。

### agent 改配置后的回填提醒

`config.yml`、`mcp.json`
等本机文件不经 nix 托管，改动只存在于当前机器。为避免遗漏回填，两层规则已就位：

- `~/.omp/agent/RULES.md`（omp 全局规则，每个会话注入）：agent 改动 `~/.omp/agent/`
  下任何配置后，必须主动提醒用户把增量回填 nix-config。
- 本仓库 `AGENTS.md` 工作原则：在本仓库内改 omp 相关内容时，同样提示回填。

手动改完 `models.yml` / `config.yml` 而没走回填流程时，以本节为对照清单。

### BoxLite 新功能默认源码调研

`~/.omp/agent/RULES.md` 要求新增 BoxLite 能力在设计、实现前读取
`skill://boxlite-feature-research`，即使用户没有明确说“调研”。纯格式、错别字和不改变能力的维护不自动触发；用户可明确跳过或缩小调研。技能发现未刷新时按绝对路径读取源文件。

个人真源为 `~/agent-assets/skills/self/good/boxlite-feature-research/`，通过
`~/.agents/skills/boxlite-feature-research`
链接供 OMP 发现。技能包含21项沙箱运行时、Agent 平台、VMM、函数沙箱、VM 工具及虚拟化绑定库的项目目录；逐项报告支持状态、固定版本源码证据与检索边界，按不同底层机制给简约 Mermaid 图，再说明 BoxLite 适配。SDK 声明不代替后端证据，未搜索到不等于不支持，历史公开源码与当前私有后端分开。

使用示例：“给 BoxLite 增加 VM 快照和恢复”会先触发调研；也可显式说“用 boxlite-feature-research 调研宿主目录共享”。新会话加载新增技能；已有会话可直接读源路径。本地规则与个人技能均需随换机恢复：从 agent-assets 恢复真源和链接，并把本节的调用规则补回
`~/.omp/agent/RULES.md`；这段行为没有通过 Nix 自动部署。

### 本机 REA 逆向 MCP

Apollo 的 `~/.omp/agent/mcp.json` 增加 `rea` stdio 服务，运行
`/home/vitus/work/rea/scripts/rea.mjs mcp`。Node `24.22.1` 与 npm `11.16.0` 固定安装在
`~/.local/share/rea/toolchain/`，客户端超时为 `450000` 毫秒；REA 的 `env`
显式选择分析引擎及 NixOS 的
`prlimit`、工具搜索路径。完整目录为 231 个 MCP 工具，未限制工具族。原配置保存在
`~/.omp/agent/mcp.json.rea.backup`，Linear、Notion 注册保留。

分析依赖位于 `~/.local/share/rea/providers/`，不切换系统：Ghidra `12.1.4`、JDK `21.0.12.1`、Kuna
`1.833`、Rizin `0.9.1`、GDB `17.2`、pwntools `4.15.0`、pwndbg `2026.09.15`、JADX headless MCP
`0.7.1`、Apktool `3.0.3`、Binwalk `3.1.0`、Unblob `26.6.4`、Wireshark `4.6.9`、sigrok-cli
`0.7.2`、WABT `1.0.42`、Wakaru `1.14.0`、mitmproxy `12.2.3`。Ghidra、Kuna 同时接受输入时，调用
`open_binary` 必须明确 `provider_id`。Frida `17.23.2` 来自仓库锁定依赖。

Cutter `2.5.0` 的当前 Nix 构建实测拒绝 Python 插件对象转换；Shiboken
ABI 是原因推断。本机隔离加载器放在
`providers/native/share/rizin/cutter/plugins/python/rea_bridge.py`，由 Qt 事件循环负责启动与退出，协议实现仍使用仓库桥接文件的未修改副本。通过
`providers/native/bin/cutter-rea` 打开目标后，MCP `cutter_command` 的 `ij`
实测返回 ELF64 分析；未启动 GUI 时没有会话。此次 offscreen 退出被 Cutter 的保存确认框阻塞，测试进程已按所属关系停止；该结果不建立无人值守的正常 GUI 退出保证。

已完成 22 项带结果断言的 stdio
MCP／OMP 实测，覆盖原生程序、双线程 core、公开 APK、固件、录制网络流、UART、WASM、JavaScript、Cutter 与隔离 Chromium 点击场景。保存后的配置通过 OMP
`18.13.1` 自身传输获得全部 231 个工具，身份为 `aligned`；REA 构建、类型检查、lint 及 MCP
schema／身份／provider 环境的 28 项测试通过。初始化证据位于
`/home/vitus/work/rea/.cache/initialization/`，不表示腾讯会议功能已经验证。

IDA、Hopper 未安装，JEB 缺调用者激活并启动的 MCP 服务；macOS 专属能力在 Linux 不可用。工具被注册不代表每个目标、平台或运行时能力都可用。

在 OMP 中执行 `/mcp reload`
或新开会话加载注册；仅 reconnect 已有条目不能代替发现新增服务。规则技能安装在
`~/.agents/skills/reverse-engineer-anything/`。此处已回填本机变更记录，
`mcp.json`、依赖及绝对路径仍非 Nix 托管，其他机器或重装后需按其本机路径重新初始化。回滚只移除
`mcpServers.rea` 后重新加载，勿用完整旧备份覆盖后续其他配置。

### 角色与自动回退

默认配置文件 `~/.omp/agent/config.yml` 里的 `modelRoles` 指定主模型，`retry.fallbackChains`
为每个角色指定另一个模型。三端使用的选择器为 `magpie/auto/glm-5.4`（GLM）和
`magpie/codex/gpt-6.3-astra`（Astra）。两者共用 J1900 网关，网关本身不可达时，换模型也无法恢复连接。

| 角色                       | 主模型和思考档                                                 | 回退模型和思考档                           |
| -------------------------- | -------------------------------------------------------------- | ------------------------------------------ |
| `default`                  | Astra，保留各机档位（Apollo `xhigh`、Athena `medium`）         | GLM `high`                                 |
| `slow`                     | Astra `xhigh`                                                  | GLM `high`                                 |
| `plan`、`vision`、`review` | Astra `high`                                                   | GLM `high`                                 |
| `advisor`                  | Astra `medium`                                                 | GLM `high`                                 |
| `smol`、`judge`、`memory`  | GLM `high`                                                     | Astra `medium`                             |
| `commit`、`widget`、`tiny` | GLM `low`                                                      | Astra `low`                                |
| `task`                     | 保留各机选择（Apollo 用 Astra `medium`，Athena 用 GLM `high`） | GLM `high` 或 Astra `medium`，与主模型互补 |

`retry.modelFallback: true` 允许在请求失败时切换模型。`judge` 单独配置回退链，`vision`
的两个候选都必须支持图片输入。`compaction.modelThresholds` 中 GLM 的阈值保留为 `f220000`。
`config.yml` 按机器维护，rebuild 和 `omp-sync-models` 都不会分发这些设置。Artemis 的部署状态见
[变更记录](./changelog/2026-12.md#omp-dual-model-roles)。

用 `omp config get modelRoles --json`、`omp config get retry.fallbackChains --json` 核对生效值，再用
`omp models magpie` 检查型号、档位和图片能力。新开普通会话，在 `/model`
查看角色和候选，确认启动时没有未知或不兼容模型的提示。OMP
19.6.1 会重新加载后续调用的路由，已运行的子任务和当前对话不会被强制切换。

回滚时只从本机 `config.yml.bak-20261214-roles.*`
备份恢复对应角色、回退链和压缩阈值。恢复前先确认网关仍提供这些模型，否则会重新出现启动告警。参见
[OMP 角色设置](https://github.com/can1357/oh-my-pi/blob/v19.6.1/docs/settings.md#models)和
[配置热加载](https://github.com/can1357/oh-my-pi/blob/v19.6.1/docs/settings.md#live-file-changes)。

## 历史配置（2026-12-10 及以前）

### 本机轻量角色（smol）

`~/.omp/agent/config.yml` 的 `modelRoles.smol` 使用
`newapi/deepseek-v4.1-flash:low`：通过已有 NewAPI 中转和网关 key 调用 DeepSeek
Flash，采用低思考档，不再让轻任务使用 Opus 的最高思考档。
[DeepSeek 官方思考参数说明](https://api-docs.deepseek.com/guides/thinking_mode) 支持
`low`；中转是否兼容以 OMP 实际请求为准。

这次仅改 `smol`，保留用户当前的默认角色
`newapi/deepseek-v4.1-flash:max`，以及其余角色、白名单、排序和 fallback。新开 OMP 会话会读取该设置；已运行会话不保证自动刷新角色。
`config.yml` 不受 Nix 托管，本节是本机变更的仓库回填记录，其他机器仍需手动设置同一个
`modelRoles.smol`，不会随 rebuild 自动同步。

验证：OMP 18.13.1 从保存的 `smol` 选择器及思考档发起真实请求，临时禁用 retry /
modelFallback 后，响应的 provider / model 为 `newapi` / `deepseek-v4.1-flash`，返回
`NEWAPI_SMOL_OK`；完整烟测进程耗时 11.42 秒，包含启动开销，不作为模型吞吐基准。临时配置已移除，未修改模板、密钥包或 flake，也未切换系统。

回滚：仅将本机 `modelRoles.smol` 改回 `scitrace/claude-opus-5-5:max`，再新开会话；保留其余设置。

### 本机自动模型 fallback

`~/.omp/agent/config.yml` 的 `retry.modelFallback` 与 `retry.fallbackChains` 是各机手工配置，不属于
`models.yml`
模板，不随 rebuild 分发，重开 OMP 会话后读取。2026-12-10 起 Athena、Apollo、Artemis 三台均设置
`retry.modelFallback: true`，并把 GLM 与 GPT 两条入口配成互为备选，写法与实测行为见
[三台客户端的模型分工与回退](#三台客户端的模型分工与回退2026-12-10)。`retry.enabled: true`、`retry.maxRetries: 10`、`retry.baseDelayMs: 500`、`retry.maxDelayMs: 300000`
不变。

此前的 `newapi/* → sci-openai/gpt-5.6-sol` 自动备选链没有恢复。2026-11 曾设
`retry.modelFallback: false` 并移除
`retry.fallbackChains`，当时跨模型回退交给网关；该做法自 2026-12-10 起由上段取代。当时在 OMP
18.13.1 上用受控本地 HTTP
400 烟测确认：开关为 false 时只请求原模型，开关打开且配了链时会调用备选模型。烟测不调用真实供应商。语义依据：[OMP 18.13.1 重试策略](https://github.com/can1357/oh-my-pi/blob/v18.13.1/docs/non-compaction-retry-policy.md)。

回滚：把 `retry.modelFallback` 改回 `false` 并清空
`retry.fallbackChains`。网关已不再把 GLM 组回退到 GPT，关闭后 GLM 用尽时直接报错。

### 三台客户端的模型分工与回退（2026-12-10）

Magpie 路由组只在同类模型之间切换，GLM 与 GPT 之间的回退由 OMP 的 `retry.fallbackChains` 完成。

| 机器    | OMP     | GLM 入口 `magpie/auto/glm-5.4`                                                                   | GPT 入口 `magpie/auto/gpt-6.2-sol`                     |
| ------- | ------- | ------------------------------------------------------------------------------------------------ | ------------------------------------------------------ |
| Athena  | 19.4.9  | `default`、`smol`、`vision`、`judge`、`commit`、`widget`、`review`、`tiny`、`memory`，均 `:high` | `plan`、`advisor`、`task` 为 `:high`；`slow` 为 `:max` |
| Apollo  | 18.13.1 | 除 `default`、`task` 外的 11 个角色，均 `:high`                                                  | `task` `:high`                                         |
| Artemis | 19.4.4  | 除 `task` 外的 12 个角色，均 `:high`                                                             | `task` `:high`                                         |

Apollo 的 `default` 为
`magpie/gemini-2/gemini-4-neon:high`，没有配链，行为不变。其余角色分工各机沿用原设置，没有随本次互相看齐。

- 网关侧：`auto/glm-5.4`（显示名 GLM-5.4，2026-12-10 前叫 Coding
  Auto）只含两个智谱 key，2026-12-10 移除了第三位的 `codex/gpt-6.1-sol`；`auto/gpt-6.2-sol` 为
  `codex/gpt-6.2-sol → sci-pro-special/gpt-6.2-sol`。组定义见
  [Magpie 共享模型网关](./magpie.md#三机-coding-auto-配置与验收快照2026-11-27)。
- 三台相同的链：`magpie/auto/glm-5.4: [magpie/auto/gpt-6.2-sol:high]`，`magpie/auto/gpt-6.2-sol: [magpie/auto/glm-5.4]`。key 是不带 thinking 后缀的模型选择器，任意档位命中；切到 GPT 固定
  `high`，切到 GLM 沿用失败请求的 thinking。`fallbackOn: any`、`fallbackRevertPolicy: cooldown-expiry`
  为默认值。
- 实测行为（本地 mock 上游，不耗额度，不含网关组内重试的耗时。响应按 J1900 历史日志的错误文本和 Magpie
  v0.1.4492 源码构造，`Retry-After`
  的取值是测试选定，不是抓取的真实响应）：Athena（19.4.9）上，周额度或 5 小时额度用尽的 429（`Retry-After`
  取约 3 天，大于 `retry.maxDelayMs`）立即切换；401 立即切换；速率限制的 429（`Retry-After`
  取 22 秒）先等 22 秒在原模型重试，持续失败时再试 5 次（约 110 秒）才切换；502 重试 5 次（约 16 秒）后切换；两边都立即失败时报错退出。Apollo（18.13.1）上，额度 429 双向立即切换，401 立即切换，速率限制 429（`Retry-After`
  取 5 秒）等 5 秒后在原模型恢复，两边都失败时各试一次后报错退出；没有跑持续限速的场景。Artemis（19.4.4）只核对了配置读数与真实
  `@task` 请求。
- 真实链路：三台 `@task` 经 `auto/gpt-6.2-sol`
  由 Codex 返回 200。未验证项：没有人为制造 GLM 双 key 用尽来观察跨模型切换，也没有在 GLM 组的真实 429 响应上抓到
  `Retry-After`。按源码，Magpie 只在休息中的成员有恢复时间时才给最终的 429 补这个头；athena 的 OMP 日志里见过它对 Codex 额度用尽的 429 这样做（2026-12-07，`retry-after-ms=253301000`）。
- 回滚：Apollo、Artemis 用各机 `~/.omp/agent/config.yml.bak-20261210-fallback` 覆盖；Athena 把
  `plan`、`advisor`、`task` 改回 `magpie/codex/gpt-6.1-sol:high`，`slow` 改回
  `magpie/codex/gpt-6.1-sol:max`，`retry.modelFallback` 改回 `false`，`retry.fallbackChains` 改回
  `{}`。这只回滚 OMP 侧；要让网关重新把 GLM 回退到 GPT，需把 `codex/gpt-6.1-sol` 加回
  `auto/glm-5.4`。

### 三台客户端的 Coding Auto 快照（2026-11-27）

本节是 2026-11-27 的验收记录。其中网关回退到 GPT 6.1 Sol、三台关闭 OMP
fallback 的做法自 2026-12-10 起不再使用，当前行为见上一节。

2026-11-27，Athena、Apollo、Artemis 的 `modelRoles`
使用相同分工：default、smol、slow、plan、vision、advisor、judge、commit、widget、review、tiny、memory 均为
`magpie/auto/glm-5.4:high`。当时主用角色走 J1900 的 **Coding Auto 路由组**，稳定请求 ID 为
`auto/glm-5.4`，智谱耗尽后回退到 GPT 6.1 Sol。`task` 独立使用
`magpie/codex/gpt-6.1-sol:high`，子任务经同一网关直接调用 GPT 6.1 Sol。

当时三台均设置 `enabledProviders: [magpie]`、`modelProviderOrder: [magpie]` 与
`enabledModels: [magpie/**]`；选择器只展示共享网关目录。各机已有直连 provider 定义不作为默认角色入口。这些是各机可写的
`config.yml` 设置，不随 Nix rebuild 分发；此快照不覆盖上文本机 NewAPI 角色记录。

三台当时的 `models.yml` 与共享模板对 GLM 入口使用相同的 `modelOverrides`：名称当时为 Coding
Auto，2026-12-10 起为 GLM-5.4；支持思考和工具、文字与图片输入、500K 上下文、128K 输出上限，并显式发送 OpenAI 格式的思考档。这是对旧版 OMP 目录解析差异的配置覆盖；不复制其余网关模型清单，也不设置默认角色。

2026-11-27 三机实测：使用保存的默认角色识别左右红蓝图片、实际执行 bash 工具并继续回复，均通过。J1900 对应六次请求均记录两个智谱账号已用 100%，只调用 Codex
6.1 Sol，思考档 high、HTTP
200，没有 NewAPI 尝试；三台角色配置的摘要一致。Athena 普通 TUI 显示 Coding Auto 与 500K。

独立问题：Athena 的 `redteam-drill-omp` 插件在 OMP 19.2.1 启动时报告缺少 `truncateToWidth`
导出；模型链路已通过，插件兼容性未在本次范围内修改。

该次网关 fallback 采用 `routing=order`、`stays=turn`：

1. `zhipu/glm-5.4#ed8c20a8fe`：智谱账号一。
2. `zhipu/glm-5.4#a03073572b`：智谱账号二。
3. `codex/gpt-6.1-sol`：Codex 订阅。

成员按具体 key ID 绑定，避免账号一的入口自动改用账号二而使顺序不明确。NewAPI 不在此组，独立的 `glm`
provider 也不参与。账号无额度或无法回答时，网关选择下一成员；当前回复的工具往返保持 `stays=turn`
亲和，下次用户发言重新按顺序选择。工作窗口统一为 500000 token。

该次 OMP 三台保持同样的错误重试：`enabled=true`、`maxRetries=10`、`baseDelayMs=500`、
`maxDelayMs=300000`；`modelFallback=false`、`fallbackChains={}`，由网关负责跨模型选择。OMP 开关为 false 不会关闭网关的组内回退。

已有会话若请求 `auto/glm-5.4`，网关按组路由；手动选中的具体型号保持其选择，需重新选 Coding
Auto。实际后端以 J1900 路由审计为准。

## Magpie 共享网关

J1900 上的单一 Magpie 实例独立管理上游、账号和路由；OMP 模板只声明 `magpie` provider，地址写
`@MAGPIE_BASE_URL@` 占位符，用 `apiKey: @MAGPIE_KEY@` 与 `discovery.type: openai-models-list`
动态读取目录，不复制模型清单或上游 key。

`@MAGPIE_BASE_URL@` 由 `omp-sync.py` 按 hostname 渲染：`j1900` 得
`http://127.0.0.1:3425/v1`（网关所在机，回环免 key），Apollo、Athena、Artemis 等客户端得
`http://192.168.100.3:3425/v1`。2026-11-08 从 Athena 迁移；Athena、Apollo、Artemis 均已连接 J1900。

`@MAGPIE_KEY@` 来自 `omp-keys.age` 的 `magpie:` 行，由 `omp-sync.py`
注入，缺失时拒绝生成。Apollo、Artemis 共用同一把网关 key；本机 `config.yml`
的白名单、provider 排序与角色需按各机策略手动维护，嵌套网关 ID 使用 `magpie/**`。模板的 Coding
Auto 能力覆盖不会自动修改默认角色或 retry 设置。

在 [J1900 调整模型目录](./magpie.md#工作站的模型目录)后，运行 `omp models refresh magpie`
并新开会话。OMP 中的 Astra 入口为
`magpie/codex/gpt-6.3-astra`。网关目录的增删不影响 OMP 单独配置的直连 provider。回环 `127.0.0.1`
只对网关所在机器有效，其他客户端使用 J1900 的局域网地址。

0.1.1846 在网关本机写自己的 LAN 地址时，会生成 `auth: none` +
LAN 地址的无效组合，被网关以 401 拒绝；此约束随网关迁到 J1900。旧 Athena 的复现见
[Magpie 共享模型网关](./magpie.md#已知上游缺陷agent-sync-写出免鉴权地址却要求-key011846)。

[`agy-astra`](./orca.md#三台工作站的终端命令) 复用此处的 Magpie 地址和凭据，启动时独立读取
`/v1/models`。用 `agy-astra models` 查看完整 ID，传给 `--model` 时省略 OMP 的 `magpie/`
前缀。OMP 的选择器白名单、角色和自动回退只影响 OMP。

网关 key 轮换、备份与已知限制见 [Magpie 共享模型网关](./magpie.md)。

2026-10-29 的 Sol 三路与 `auto/gpt-6.1-sol`
组曾统一为 500K、Codex 优先、`stays=auto`，区别于上述 Coding Auto 的
`stays=turn`。500K 是保守工作预算，不是实测硬上限；Codex 已验证 528147-token 输入，SCI 两路容量测试因小请求 EOF 阻塞。具体计数口径、已验证范围和旧会话处理见
[Sol 共同窗口实测](./magpie.md#sol-共同工作窗口与实测边界2026-10-29)。

## 新增 provider / 模型（标准流程）

统一操作规范见仓库技能：[omp-provider](../.agents/skills/omp-provider/SKILL.md)。它覆盖 API key /
OAuth 分流、两仓库发布顺序、增量合并、候选生成、选择器回归与回滚。在本仓库启动的新 OMP 会话会自动发现它，可用
`/skill:omp-provider` 调用。

- `nix-config` 管模板与占位符校验；`my-secrets` 只在新增或更新 API
  key 时修改。已有 key 可复用时，不重写密钥包、不无意义更新 flake。
- 本机 `config.yml` 的白名单与排序需增量更新，保留旧 provider、默认角色和 fallback。
- 模型 ID 内含 `/` 时用 `provider/**`，例如 Apollo 的 `magpie/**`；`magpie/*` 的 `*` 不跨
  `/`，会漏掉嵌套模型 ID。此处是 `enabledModels`
  的 glob 规则，区别于 retry 的 provider 通配符；具体历史证据见
  [Magpie Auto 路由验收](./magpie.md#apollo-auto-路由可见性与-lan-验收2026-10-29)。
- 验收必须包括普通新会话的 `/model`；目录列表和显式 `--model` 请求成功不能代替它。

当前 glm provider：`https://open.bigmodel.cn/api/coding/paas/v4`（GLM Coding Plan，
`api: openai-completions`），模型 `glm-5.3` / `glm-5.3-flash` / `glm-5.2`，选择器 `glm/<model>`。

## 模型显示名

模板统一使用 `provider · 模型名称`，例如 `sci-openai · GPT-5.6 Sol`、
`newapi · GLM 5.3`、`glm · GLM 5.3`。状态栏只显示模型名称时，也能辨认实际通道。

- 8 个 API-key provider 的 76 条模型定义直接设置 `models[].name`。
- 内置 `anthropic` / `openai-codex` 使用仅含 `name` 的 `modelOverrides`；不配置 `apiKey`、`baseUrl`
  或 `api`，保留官方 OAuth、端点与模型能力。OMP 升级新增内置型号后，需同步补充该型号的显示名覆盖。
- `id`、`provider/model-id` 选择器、角色与 fallback 引用均不变。显示名不是请求中的模型 ID。

本机已用仓库中的脚本与模板重新生成配置，无需切换系统。尚未 rebuild 时，已安装的 `omp-sync-models`
仍引用旧 Nix store 模板，再运行它会恢复旧显示名；可在仓库根目录用
`python3 home/base/core/omp-sync.py /run/agenix/omp-keys home/base/core/omp-models.yml.in ~/.omp/agent/.models.generated.yml`
按当前模板生成，文件权限保持 `0600`，然后重开 omp 会话。正常更新系统配置后，安装的 `omp-sync-models`
才会引用新模板。

回滚：恢复 `models[].name` 原名称，并移除两组仅用于命名的 OAuth
`modelOverrides`，再按同一生成流程同步。配置依据：[OMP 18.13.1 模型配置文档](https://github.com/can1357/oh-my-pi/blob/v18.13.1/docs/models.md)。

## scitrace provider（Claude 中转）

中转的 Claude 系列放在 `scitrace`
provider（`https://sub.scitrace.cc`，`api: anthropic-messages`），选择器为
`scitrace/<model>`；key 占位符沿用 `@ANTHROPIC_KEY@`（omp-keys 中的 `anthropic:` 行）。

该 provider **不能命名为 `anthropic`**：同名的自定义 provider 会覆盖 OMP 内置 `anthropic`
的 baseUrl。此时用 `/login` 登录 Anthropic 账号后，OMP 会把官方 OAuth token 发到中转站，所有
`anthropic/<model>` 请求返回 `401 {"code":"INVALID_API_KEY"}`。内置 `anthropic`
保留给官方 OAuth（`api.anthropic.com`）。

改名后需 `omp-sync-models` 重新生成，并重开已运行的 omp 会话（进程启动时读取配置）。验证：

```bash
omp -p --model anthropic/claude-opus-5-5 --no-tools "只回复 ok"
# ~/.omp/logs 最新日志中请求应指向 api.anthropic.com，而不是 sub.scitrace.cc
```

## deepseek provider（官方 API key 直连）

`deepseek` 使用官方 `https://api.deepseek.com`，协议为 `openai-completions`，与 `newapi`
中转并存。复用密钥包原有 `deepseek:` 行，模板引用 `@DEEPSEEK_KEY@`； `omp-sync.py`
缺失校验包含该占位符，缺 key 时拒绝写出配置。本次未修改 my-secrets 或 flake 锁定。

| 选择器                     | 显示名                                | 输入       | 上下文 / 输出上限 |
| -------------------------- | ------------------------------------- | ---------- | ----------------- |
| `deepseek/deepseek-flash`  | `deepseek · DeepSeek V4.1 Flash 1017` | 文本、图片 | 1000000 / 384000  |
| `deepseek/deepseek-v4-pro` | `deepseek · DeepSeek V4 Pro`          | 文本       | 1048576 / 393216  |

Flash 的正式 API ID 是 `deepseek-flash`，当前对应 V4.1-Flash-1017。本机 `enabledModels`
只精确加入上述两个选择器；OMP 内置目录仍保留的旧 Flash 别名不在白名单中。 `modelProviderOrder` 加入
`deepseek`，默认角色与 fallback 不变。

**密钥不能混用**：`newapi/deepseek-*` 使用 `newapi:` 网关 key；`deepseek/deepseek-*` 才使用
`deepseek:` 官方 key。不能把官方 key 发给 newapi。

验证：OMP 18.13.1 中临时关闭 retry / modelFallback，Flash 低思考模式返回
`DEEPSEEK_FLASH_OK`，Pro 非思考模式返回
`DEEPSEEK_PRO_OK`；缺 key 回归测试通过。刷新模型目录后，未指定 `--model` 的普通新会话 `/model`
同时显示 `deepseek`、 `openai-codex`、`anthropic` 与其余原有 API-key 通道，默认仍为
`openai-codex/gpt-6.1-sol`。

回滚：仅移除本次 `deepseek` 模板块、占位符校验和本机白名单 / 排序新增项，安全重生成；保留
`newapi`、所有 OAuth 凭据与原有官方 key。模型依据：[官方接入文档](https://api-docs.deepseek.com/)、
[Flash 1017 发布说明](https://api-docs.deepseek.com/news/news261017)。

## newapi provider（国产五家中转，2026-10-27）

`newapi` provider 走自建 newapi 中转（`https://newapi.samuka007.top/v1`，
`api: openai-completions`），key 为 omp-keys 中的 `newapi:` 行，模板占位符
`@NEWAPI_KEY@`。每家国产模型选主力，选择器 `newapi/<model>`：

| 家       | 选择器                                                 | 说明                                                                                        |
| -------- | ------------------------------------------------------ | ------------------------------------------------------------------------------------------- |
| DeepSeek | `newapi/deepseek-v4-pro`、`newapi/deepseek-v4.1-flash` | v4-pro 为旗舰推理；contextWindow 1M、maxTokens 393216                                       |
| GLM      | `newapi/glm-5.3`、`newapi/glm-5.3-flash`               | 与官方 `glm` provider 同型号互为备份（newapi 侧 maxTokens 需 ≤131072，上游按 GLM 限额校验） |
| Kimi     | `newapi/kimi-k3.1-pro`、`newapi/kimi-k2.7-code`        |                                                                                             |
| Qwen     | `newapi/qwen3.8-max`、`newapi/qwen3.7-max`             |                                                                                             |
| MiniMax  | `newapi/MiniMax-M3`                                    |                                                                                             |

注意事项：

- **baseUrl 必须带 `/v1`**。omp 对 openai-completions provider 的请求路径是
  `/chat/completions`（不含版本前缀），baseUrl 少写 `/v1`
  时网关把错误路径吞成空 200 流，表现为模型空响应、`outputTokens=0`、empty-stop 重试耗尽。
- 中转目录里列出的型号不一定有可用通道（如 `qwen3-coder-480b-a35b-instruct`、 `qwen3.5-plus`
  实测 404），新增型号前先 `curl /v1/chat/completions` 实测。
- 官方 `deepseek` 与 `newapi`
  独立并存，分别使用各自的 key。当前[角色与自动回退](#角色与自动回退)使用 Magpie。
- 原 `openai` provider（scitrace 中转 GPT 系，`api: openai-responses`）已于 2026-10-27 改名为
  `sci-openai`（key 行与占位符同步改名），`openai` 这个名字让给将来的官方直连（内置 provider）。

回滚：仅移除模板 `newapi` 块、`omp-sync.py` 的 `@NEWAPI_KEY@`
校验和本机对应选择器项，再安全生成。保留官方 `deepseek` 和 OAuth 通道；athena 的 Hindsight 已改用
`magpie:` key，删除 `newapi:` key 前先确认没有其他服务在用。

## openai-codex provider（ChatGPT 官方 OAuth，2026-10-28）

ChatGPT 官方认证由 `omp login` 管理，OAuth 凭据存在 omp 凭据库（provider 为 `openai-codex`、type
`oauth`），不进入模板或密钥包。模型能力来自内置 catalog；模板仅通过 `modelOverrides` 给显示名加
`openai-codex · ` 前缀，不重新定义模型能力或认证。

注意 `openai`（API-key 型，api.openai.com）与
`openai-codex`（ChatGPT 后端）是两个内置 provider：ChatGPT 账号 OAuth 只点亮
`openai-codex`；`openai` 没有 API key 时其 61 个目录模型均不算可用。

**模型选择器（/model、Ctrl+P）= 有可用凭据的 provider ∩ `enabledModels` 白名单**；
`modelProviderOrder` 只影响排序不过滤。因此 `enabledModels` 必须包含
`openai-codex/*`（2026-10-28 已加，`modelProviderOrder` 同步加
`openai-codex`），否则 OAuth 通道在选择器里整组不可见——表现为"openai 走官方 OAuth 却没模型可选"。

验证：`omp --model openai-codex/gpt-6-sol -p --no-session --thinking low 'Reply with exactly: ok'`
实际返回。

## google-ai-ultra provider（Google AI Ultra 试点 OAuth，2026-12-11）

Google AI Ultra 试点的登录由 `omp login`
管理，凭据归 OMP 登录流程，绑定登录的那台机器，不进入模板或密钥包，也不经 Magpie。模板不需要新增 provider，模型能力来自内置 catalog。

选择器规则同 `openai-codex`：`enabledModels` 必须包含 `google-ai-ultra/*`，`modelProviderOrder`
同步加
`google-ai-ultra`。2026-12-11 已在 Athena、Apollo、Artemis 加入这两项；Athena 已完成登录，`omp models google-ai-ultra`
列出 4 个模型。纯文本请求实测：`gemini-4-neon`、`gemini-4-hydrogen`、`gemini-4-carbon` 都返回
`ok`；`gemini-3.5-flash-lite` 返回
`404 … not supported by any configured account in this group`，当前不可用。验证命令：
`omp --model google-ai-ultra/gemini-4-neon -p --no-session --thinking low 'Reply with exactly: ok'`。

数组项用 `omp config set <key> '<JSON 数组>'` 设置，传入的是完整数组，会整体覆盖；改之前先
`omp config get` 记下原值。回滚时把 `enabledModels` 和 `modelProviderOrder` 末尾的这两项去掉。

试点的期限、数据条款和不要走的路线见 [Antigravity 接入调研](./antigravity-research.md)。

## 修改 key

1. 在 my-secrets 仓库更新明文并重新加密：`age -e -o omp-keys.age $(recipients) 明文文件`（recipients 取自
   `recipients.nix` 的共享公钥列表）。
2. 提交推送 my-secrets。
3. nix-config 更新 `mysecrets` flake input。
4. 目标机器重新解密（`darwin-rebuild switch` / `nixos-rebuild switch` 触发 agenix）后运行
   `omp-sync-models`。

## 约束与注意事项

- **key 不进 Nix store**：模板只含占位符；含明文 key 的文件只存在于用户目录，勿提交到任何 git 仓库。
- **不要硬链接到 store**：omp 需要在其 agent 目录写锁；`models.yml.lock`
  为目录内独立文件，指向用户目录生成文件的软链接不受影响。
- 幂等保护：`home.activation.ompModels` 在 `models.yml`
  缺失或不是软链接时生成（普通文件会被替换为软链接）；已是软链接则跳过。
- NixOS 主机需开启 `modules.secrets.desktop.enable`（apollo 已开启）才会解密
  `omp-keys`；缺少该文件时激活只打印警告，不阻断 rebuild。

## 免密部署的 sudo 规则

`darwin-rebuild switch` 需要 root。为让 omp
agent 无需人工输密码即可切换，仅对这条命令开放免密（最小权限，其余 sudo 照旧要密码或 Touch ID）。

规则在 `hosts/darwin-artemis/default.nix` 的 `security.sudo.extraConfig` 里声明，nix-darwin 把它写进
`/etc/sudoers.d/10-nix-darwin-extra-config`，随每次部署重新生成：

```
vitus ALL=(ALL) NOPASSWD: /nix/store/*/bin/darwin-rebuild switch
```

- `/nix/store/*` 通配任意 store 哈希（darwin-rebuild 每次重建路径哈希会变），且只匹配不带参数的
  `switch`。
- 切换命令是
  `sudo -n /run/current-system/sw/bin/darwin-rebuild switch`，要在干净且位于目标提交的检出里执行。
  `just remote-host artemis sync` 可以把远端部署检出同步到 `origin/main`。
- `just local` 和 `just remote-host artemis` 走 `scripts/deploy.sh` /
  `scripts/deploy-remote.sh`，提权部分不在这条规则里，人工执行时照常用 Touch ID 或密码。
- 新装机器上还没有这条规则，第一次切换需输一次密码。
- 回滚：删掉这段声明后部署一次。

## 配置入口

- `home/base/core/omp.nix`：activation 生成逻辑 + `omp-sync-models` 脚本
- `home/base/core/omp-models.yml.in`：模型模板
- `secrets/catalog.nix` 为 Darwin 和 NixOS 生成 `age.secrets."omp-keys"` 声明（解密至
  `/run/agenix/omp-keys`，owner 为用户）
- `my-secrets/secrets.nix`：`"omp-keys.age".publicKeys`
