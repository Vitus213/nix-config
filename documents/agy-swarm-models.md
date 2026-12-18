# Antigravity CLI 里用 Neon 协调 GPT

## 先区分两种登录方式

以下示例只适用于两个模型都走 Magpie 的情形。本次 `agy models` 继承了
[agy-astra 的网关环境](../home/base/tui/agy-astra.js)，其中 `gemini-2`
是[按余额计费的 API key 上游](./magpie.md#上游与凭据)，`codex`
是 Magpie 管理的订阅。关闭子进程的三个 `AGY_LLM_GATEWAY_*` 变量后，原生 `agy models`
要求登录，未取到 Google 账号目录。

[Swarm 文档](https://antigravity.google/docs/swarm.md)允许按成员选择当前选择器中的模型，未说明可按成员切换认证来源。现有启动器没有把 Google 账号 Neon 和 Magpie
Astra 合并。要保留 Google 账号额度，可考虑在原生 AGY 里通过独立工具调用 Magpie 上的 Astra，结果交回主会话。这条路径需要额外接入，尚未验证。

[Swarm 官方说明](https://antigravity.google/docs/swarm.md)允许协调者为单个或全部成员指定模型，前提是当前账号能在模型选择器里选到它。当前会话担任协调者，成员默认继承该会话的模型。因此，使用 Neon 启动会话后，需要在
`/swarm` 提示中明确指定哪些成员使用 GPT。

2026-12-17 本机 `agy --version` 返回 `1.5.28`，`agy models` 同时列出 `gemini-2/gemini-4-neon-xhigh`
和 `codex/gpt-6.3-astra`。本次未启动 Swarm，尚未验证跨模型执行。

## 一个 AGY 主会话里持续委派

用户一直与 Neon 对话。按[官方 Swarm 的工作方式](https://antigravity.google/docs/swarm.md)，Astra 成员默认在独立对话里启动，Neon 要在任务说明中提供目标、必要上下文和验收条件。Astra 通过共享看板汇报。Neon 可以再次提及同一成员要求补充或返工，最后由 Neon 向用户汇总。成员等待时不消耗 token。看板对所有成员可见，任务说明里避免放入密钥。

[普通自定义子代理](https://antigravity.google/docs/subagents.md)的 `model` 字段只文档化了
`inherit`、`flash` 和 `pro`，无法据此保证能绑定
`codex/gpt-6.3-astra`。需要指定完整模型 ID 时优先用 Swarm。

## 两轮验证

按 [CLI 参考手册](https://antigravity.google/docs/cli/reference.md)，可用
`agy-astra --model gemini-2/gemini-4-neon-xhigh` 为当前会话选定 Neon，再通过 `/model`
核对 GPT 是否可选。这里用[本仓库的启动器](./orca.md#三台工作站的终端命令)加载 Magpie 目录。它默认自动批准工具请求。已有网关会话可直接用
`/model` 切到 Neon，再输入下面的指令。

```text
/swarm 你继续用 Neon 协调。仅给 @solver 指定 codex/gpt-6.3-astra，其他成员沿用 Neon。
先让 @solver 自选一个四位数并发到看板，等收到回复再唤醒同一个 @solver，让它把上次的数加 7。
你核对两次回复并汇总。全程不读写文件、不执行命令。指定模型不可用就停止并报告。
```

用 `/swarm board` 或 `Alt+S` 查看 Roster 中各成员实际使用的模型。确认两次回复都来自同一位
`@solver`，并核对加法结果。只看回复内容无法确认模型身份。若需更换模型，可让协调者为等待中的成员切换并保留其对话。成员额度耗尽时会暂停，额度恢复后需发消息唤醒。详见
[Swarm 的成员状态与 CLI 看板说明](https://antigravity.google/docs/swarm.md)。

## 额度判断

[启动器](../home/base/tui/agy-astra.js)按模型 ID 转发请求。`agy usage` 若无摘要，可按
`magpie quota --help` 查询对应网关的 `GET /v1/magpie/quotas`，分别查看 `gemini-2` 的余额与 `codex`
的用量窗口。余额和窗口不能保证单次请求成功。Swarm 会增加用量，GPT 额度耗尽时可改由仍有额度的 Neon 执行。
