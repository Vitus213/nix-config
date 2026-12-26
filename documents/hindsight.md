# Hindsight Agent 记忆后端

本文记录 Hindsight（agent 长期记忆服务）的部署方式、LLM 配置，以及它作为 omp memory
backend 的接入与使用。2026-10 起服务端常驻 **athena**（NixOS 容器服务），此前跑在 artemis（macOS
colima）。

## 概述

[Hindsight](https://hindsight.vectorize.io/) 是开源 agent 记忆系统（PostgreSQL 存储），提供
`retain`（存入）/ `recall`（检索）/ `reflect`（综合问答）三类操作。omp 原生支持
`memory.backend: hindsight`，各机器的 omp 通过局域网 HTTP 访问 athena 上的服务端。

## 部署架构

```
┌──────────────────── athena（NixOS，192.168.100.11）────────────────────┐
│  oci-containers（podman 后端，hosts/olympians-athena/hindsight.nix）   │
│   └─ hindsight 容器（ghcr.io/vectorize-io/hindsight:latest）           │
│        ├─ REST API  :8888   ← 局域网 omp memory backend               │
│        ├─ Web UI    :9999                                              │
│        └─ 嵌入式 PostgreSQL（pg0）→ podman 卷 hindsight-data           │
│  LLM key：/run/hindsight/llm.env（0600，启动时从 agenix 读取）       │
└────────────────────────────────────────────────────────────────────────┘
        ▲                    ▲
   apollo（omp）          artemis（omp）
   http://athena:8888    http://100.64.0.18:8888
```

- 服务定义：`hosts/olympians-athena/hindsight.nix`（`hosts/olympians-athena/default.nix`
  导入）；容器后端 podman 由 `modules/nixos/desktop/virtualisation.nix` 统一提供。
- HTTP API 使用 `http://athena:8888`，MCP 使用 `http://athena:8888/mcp`，Web UI 使用
  `http://athena:9999`。Athena 当前关闭防火墙，两个端口已在 `networking.firewall.allowedTCPPorts`
  声明。
- 客户端地址：apollo 与 athena 本机的 omp 用 `http://athena:8888`；artemis 的 `apiUrl` 是
  `http://100.64.0.18:8888`（athena 的 Tailnet 地址）。
- 容器共享内存由 `hindsight.nix` 的 `--shm-size=1g` 限定为 1
  GiB，按需使用。内嵌 PostgreSQL 为新库并行创建向量索引时，单次申请约 509 MiB，超过
  [Podman 6.1.4 默认的 64 MiB](https://docs.podman.io/en/v6.1.4/markdown/podman-run.1.html#shm-size-number-unit)。出现
  `could not resize shared memory segment` 时，用 `sudo podman exec hindsight df -h /dev/shm`
  检查容器内的上限和余量。验证时创建临时库并清理，只检查 `/health` 无法覆盖建索引这一步。
- 数据持久化：podman 卷 `hindsight-data` 挂载容器内 `/home/hindsight/.pg0`。注意 athena 的 podman
  `autoPrune --all`
  每周清理未被引用的资源——**卷被容器引用即安全**；导入数据前先确保容器已创建并停机（见迁移一节）。

## LLM 与 Embedding 配置

| 项                                            | 值                                | 说明                                          |
| --------------------------------------------- | --------------------------------- | --------------------------------------------- |
| `HINDSIGHT_API_WORKER_ID`                     | `athena-hindsight`                | 容器重建后回收同一 worker 的未完成作业        |
| `HINDSIGHT_API_LLM_PROVIDER`                  | `openai`                          | OpenAI 兼容协议                               |
| `HINDSIGHT_API_LLM_BASE_URL`                  | `http://192.168.100.3:3425/v1`    | J1900 Magpie 网关                             |
| `HINDSIGHT_API_LLM_MODEL`                     | `auto/glm-5.4`                    | 写入提取、综合问答等 LLM 操作                 |
| `HINDSIGHT_API_REFLECT_WALL_TIMEOUT`          | `900`                             | 综合问答与心智模型刷新的总时限，单位秒        |
| `HINDSIGHT_API_CONSOLIDATION_LLM_MODEL`       | `auto/glm-5.4`                    | 归并与主模型共用同一配置值                    |
| `HINDSIGHT_API_CONSOLIDATION_LLM_TIMEOUT`     | `240`                             | 单次归并调用限时，单位秒                      |
| `HINDSIGHT_API_CONSOLIDATION_LLM_MAX_RETRIES` | `0`                               | 归并层自行重试，关闭调用内部重试              |
| `HINDSIGHT_API_LLM_API_KEY`                   | `/run/hindsight/llm.env`          | 服务每次启动从 agenix 的 `magpie:` 行提取     |
| Embeddings                                    | `local`（BAAI/bge-small-en-v1.5） | 镜像内建 ONNX 模型，无外部 embedding API 依赖 |

模型是 Magpie 网关上的 `auto/glm-5.4`（GLM-5.4 分组）。2026-12-25 从 `codex/gpt-6.3-astra`
换过来：Astra 额度用尽后，写入提取和归并全部停放。换模型前核对三点：网关 `/v1/models` 里有这个
ID；Hindsight 要求模型遵循 JSON schema、输出上限至少 65,000
token；容器启动时会向每个模型发一次测试调用，失败只记警告。GLM-5.4 是思考模型，推理与输出共用额度，输出慢或被截断时用
`HINDSIGHT_API_LLM_REASONING_EFFORT`
调低思考量。[Hindsight 1.1 模型文档](https://hindsight.ai/oss/1.1/developer/models)

systemd 用 `RuntimeDirectory` 创建权限为 `0700` 的 `/run/hindsight`，服务每次启动用 `install -m 600`
创建运行时环境文件，再写入网关 key；凭据不进 Nix store。轮换 `/run/agenix/omp-keys` 中的 `magpie:`
key 后，重启 `podman-hindsight.service` 即可读取新值。不再使用此前 NewAPI 的
`/var/lib/hindsight/hindsight.env` 持久化文件。 [J1900 Magpie 网关与认证](./magpie.md)

## 启动、停止与自启

服务由 NixOS 声明的 `podman-hindsight.service` 管理，随 Athena 启动。

```bash
systemctl status podman-hindsight       # 状态
sudo systemctl stop podman-hindsight    # 停止（数据卷保留）
sudo podman logs -f hindsight           # 容器日志（LLM 调用失败在此可见）
sudo podman ps                          # 容器列表（athena 的 docker 命令是 podman 兼容别名）
```

## omp 集成（per-project-tagged）

各机器用户级 `~/.omp/agent/config.yml`（手工维护的本机文件）：

```yaml
memory:
  backend: hindsight
hindsight:
  apiUrl: http://athena:8888
  scoping: per-project-tagged
  autoRecall: true # 每会话首轮自动召回
  autoRetain: false # 不再每 3 轮自动保留，见下文写入策略
```

artemis 的 `apiUrl` 是 `http://100.64.0.18:8888`（athena 的 Tailnet 地址），其余机器用上面的地址。

`per-project-tagged` 是默认 scoping，行为：

- 写入：所有项目的记忆进入同一共享 bank，并附带项目 tag。
- 项目 tag 命名：仓库主 checkout 根目录的 basename 小写（同一仓库的所有 worktree 归一到同一目录），如
  `~/code/nix-config` → `project:nix-config`。
- 检索：同时召回本项目 tag 的记忆与未标记的全局记忆。

其他 scoping 选项：`global`（单一共享 bank）、`per-project`（每项目独立 bank）。如需临时改检索预算/自动召回等，见 omp
`environment-variables.md` 的 `HINDSIGHT_*`（18 个覆盖项）或 `hindsight.*` 设置（如 `recallBudget`、
`retainEveryNTurns`、`autoRecall`、`autoRetain`）。

<a id="omp-retain-policy"></a>

### 写入策略：自动召回 + 按需保留

2026-12-25 起 Apollo、Athena、Artemis 的 omp 关闭每 3 轮一次的自动保留（各机器
`~/.omp/agent/config.yml` 里
`hindsight.autoRecall: true`、`autoRetain: false`），召回不变。写入改为两条路径：

- **手动保留**：会话内调用 `retain` 工具，或 `/memory enqueue` 触发一次保留，只写最终成立的结论。
- **夜间蒸馏**：Linux 用用户级定时器 `omp-memory-distill.timer`，macOS 用 launchd 代理
  `org.nix-community.home.omp-memory-distill`，都是每天 23:50 触发，随机延迟 10 分钟以内。Linux
  上关机错过的在下次开机补跑；macOS 只补跑睡眠时错过的触发，关机或未登录时错过的不补。`home/base/tui/omp-memory-distill/`
  下的脚本为每个有新增轮次的会话启动一个无头 omp（模型
  `magpie/auto/glm-5.4:high`），按提示词读完新增轮次，先 `recall` 去重，再用一次 `retain`
  提交最终结论。

关闭自动保留的原因是写入量。2026-12-18 至 12-25 的七天里，Hindsight 库 `omp` 的后台作业经
`codex/gpt-6.3-astra` 消耗：

| 操作                   | 调用次数 | token    |
| ---------------------- | -------- | -------- |
| 归并 consolidation     | 12,577   | 6,490 万 |
| 写入提取 retain        | 2,668    | 1,250 万 |
| 心智模型刷新           | 1,215    | 690 万   |
| 归并去重与心智模型增量 | 380      | 250 万   |

这些后台作业处理的是保留进来的记忆，自动保留每 3 轮送写一次会话内容。关闭后，写入量取决于手动保留和夜间蒸馏的条数。2026-12-25 实测，蒸馏一个 4–9 轮的会话约 2 分钟，写入 3–4 条。

夜间任务的边界：

- 每晚最多 12 个会话，每个会话一次最多读 60 轮，轮数不够的留到下个晚上；新增不足 2 轮、或 5 分钟内仍有写入的会话不处理。
- 单个会话限时 20 分钟、模型花费上限 1 美元。同一会话从同一起点连续失败 3 次后跳过那段轮次，并在日志里列出轮次范围。
- 需要 omp 19.5.1 及以上，无头会话靠 `--output-schema` 拿结构化结果。版本不够时日志里是
  `unknown flag: --output-schema`，会话不推进；升级办法见
  [nushell-ai-agent-aliases.md](./nushell-ai-agent-aliases.md)。
- 高水位保存在 `~/.local/state/omp-memory-distill/state.json`，Apollo 上该目录位于
  `/persistent`。首次运行把所有会话记为已处理；要补一段历史，用 `--init-since '<ISO 时间>'`
  指定起点，此后的会话从头蒸馏。
- 写入照常经过 omp 的 Hindsight outbox，由服务端排队提取和归并。

```bash
systemctl --user list-timers | grep distill        # 下次触发时间（Linux）
omp-memory-distill --dry-run                       # 只列出会处理的会话，不调用模型
systemctl --user start omp-memory-distill.service  # 立即跑一次（Linux）
journalctl --user -u omp-memory-distill -n 50      # 每个会话写入的条数和内容（Linux）
launchctl kickstart -k "gui/$UID/org.nix-community.home.omp-memory-distill"  # 立即跑一次（macOS）
tail -n 50 ~/Library/Logs/omp-memory-distill.log   # 每个会话写入的条数和内容（macOS）
```

`~/.omp/agent/config.yml` 是本机文件，新机器要手工加上 `hindsight.autoRecall: true` 和
`autoRetain: false`。改动之前已经开着的 omp 会话在重启前仍会自动保留。

### 常用操作

| 操作               | 命令                                                |
| ------------------ | --------------------------------------------------- |
| 查看注入的记忆内容 | omp 会话内 `/memory view`                           |
| 记忆统计 / 诊断    | `/memory stats` / `/memory diagnose`                |
| 立即触发保留       | `/memory enqueue`                                   |
| 检索/存入/综合     | agent 工具的 `recall` / `retain` / `reflect`        |
| 心智模型维护       | `/memory mm list`                                   |
| 预览夜间蒸馏       | `omp-memory-distill --dry-run`                      |
| 立即跑一次蒸馏     | `systemctl --user start omp-memory-distill.service` |
| 查看蒸馏日志       | `journalctl --user -u omp-memory-distill -n 50`     |

注意：`/memory clear` 只清本地会话状态与召回缓存，**不会删除服务端 bank**；删除 bank 需用 Hindsight
UI（`http://athena:9999`）或 API。

## 从 artemis 迁移数据（已定流程，供复查/回退）

artemis 的旧 Darwin
launchd 模块、Compose 文件及仅为它安装的 Docker/Colima/Compose 声明已退役。旧实例的 Docker 卷、Colima 磁盘、容器及用户凭据均未删除；配置清理本身不停止现有运行实例。以下保留数据迁移步骤，需先手动提供容器工具。旧数据卷名应以
`docker volume ls` 的实际结果为准：Compose 的项目名前缀可能使其名为 `hindsight_hindsight-data`。

1. **停 artemis 侧写入**：如果旧 launchd agent 仍加载，先卸载 `hindsight-compose` 和
   `hindsight-colima`，避免定时重新启动；再以 `docker stop hindsight` 停容器。不删除卷。
2. **导出卷**（容器停机后 tar，避免 PG 数据不一致）：
   ```bash
   docker run --rm -v hindsight-data:/data -v /tmp:/backup alpine \
     tar czf /tmp/hindsight-data.tgz -C /data .
   ```
3. **传输**：`scp /tmp/hindsight-data.tgz athena:/tmp/`。
4. **athena 导入**（容器已由 rebuild 创建并停机）：
   ```bash
   sudo podman run --rm -v hindsight-data:/data -v /tmp:/backup:ro alpine \
     sh -c 'tar xzf /tmp/backup/hindsight-data.tgz -C /data'
   sudo systemctl start podman-hindsight
   ```
5. **切换客户端**：apollo 的 `~/.omp/agent/config.yml` 把 `hindsight.apiUrl` 改为
   `http://athena:8888`，artemis 改为 `http://100.64.0.18:8888`，重开 omp 会话。
6. **artemis 退役声明**已完成；下一次 Darwin 激活移除旧 launchd 声明。旧卷与容器数据继续保留，任何数据删除都应作为单独的人工操作，不能由配置清理顺带执行。

## 验证

```bash
curl -s http://athena:8888/health        # 服务端就绪（status: healthy, database: connected）
curl -s http://athena:8888/docs          # API 文档页（FastAPI）
curl -s http://athena:8888/version       # API 版本与已启用功能
ssh athena -- sudo podman logs hindsight
```

`/health` 只检查服务和数据库。Athena 没有启用 `health/llm`。用 `dry-run-extract`
发起真实提取请求，测试内容不会写入记忆库。再按操作核对模型与状态，归并结果要看实际完成的归并请求。

```bash
BANK=http://athena:8888/v1/default/banks/omp
curl -fsS -H 'Content-Type: application/json' \
  -d '{"content":"The fictional Skylark team meets every Thursday in Room 27."}' \
  "$BANK/memories/dry-run-extract" | jq '.facts | length'
curl -fsS "$BANK/llm-requests?provider=openai&limit=20" \
  | jq '.items[] | {started_at, operation, model, status}'
```

注意：早期版本的 `/api/health`、`/banks` 路径已不存在，以 `/health` 与 `/docs` 为准。

omp 每会话首轮自动召回（`hindsight.autoRecall`）。自动保留已关闭，写入路径见[写入策略](#omp-retain-policy)。

## 故障排查

- 容器起不来 / API 无响应：`ssh athena -- sudo podman logs hindsight`
  看启动错误；首次启动会做 embedding 维度探测与 LLM 连通性校验，relay 不通会记 4xx/5xx 但服务仍启动（LLM 相关操作降级）。
- LLM 返回 400 时，核对 `HINDSIGHT_API_LLM_MODEL` 与 J1900 Magpie 的 `/v1/models` 目录。
- LLM 返回 401 时，检查 agenix 解密的 `/run/agenix/omp-keys` 是否包含 `magpie:` key，然后重启
  `podman-hindsight.service`。
- 中转模型拒绝 `response_format` 时，可在 `hindsight.nix` 的 environment 加
  `HINDSIGHT_API_LLM_STRUCTURED_OUTPUT_FORCED_TOOL = "true";`（强制工具调用式结构化输出）。
- 拉镜像慢/失败：athena 经软路由透明代理直连 ghcr.io 即可（历史 FlClash / 镜像站方案均已废弃）。
- 卷被误清（`podman volume ls`
  无 hindsight-data）：autoPrune 只清未引用资源，容器存在即不会发生；若被手动删除，按上文迁移一节从 artemis 备份重新导入。
- 夜间蒸馏没有写入：Linux 看 `journalctl --user -u omp-memory-distill -n 50`，macOS 看
  `~/Library/Logs/omp-memory-distill.log`。提示“没有新增轮次的会话”属正常；同一会话从同一起点连续失败
  3 次会跳过那段轮次，日志里列出轮次范围。要重试，把 `~/.local/state/omp-memory-distill/state.json`
  里该会话的 `turns` 改回起点，或删掉整个文件后用 `--init-since`
  重新建立。

<a id="reflect-wall-timeout"></a>

### 心智模型刷新超时

Athena 给每次心智模型刷新和每次 Reflect 综合问答各留 900 秒。刷新期间的多轮检索、模型调用和增量编辑共用这段时间。单次归并调用仍限时 240 秒。超过总时限时，已入库的记忆仍可召回，心智模型保留上次成功的内容。

检查 `refresh_mental_model` 作业的 `status` 和 `error_message`，并核对对应模型的
`last_refreshed_at`。若同一模型多次超时，修复后只需按原模式刷新一次。回滚时删除
`HINDSIGHT_API_REFLECT_WALL_TIMEOUT` 并重新部署 Athena，恢复默认的 300 秒。参见
[Hindsight 1.1.0 的超时配置](https://github.com/vectorize-io/hindsight/blob/v1.1.0/hindsight-docs/docs/developer/configuration.mdx#L2526)。

### 归并积压、停滞与额度停放

所有机器、所有项目的 omp 写入同一个库 `omp`，每条记忆带 `project:<仓库名>` 标签。`retain`
写入的原始记忆由后台归并作业整理成观察结论，每轮处理 100 条，完成后自动排下一轮。作业的完整语义见
[Hindsight 1.1 作业文档](https://hindsight.ai/oss/1.1/developer/api/operations)。

```bash
BANK=http://athena:8888/v1/default/banks/omp
curl -fsS "$BANK/stats?refresh=true" | jq '{pending_consolidation, failed_consolidation, total_observations}'
curl -fsS "$BANK/operations?type=consolidation&limit=5" \
  | jq '.operations[] | {id, status, updated_at, next_retry_at, progress}'
curl -fsS "$BANK/operations?status=processing&exclude_parents=true&limit=100" \
  | jq '.operations[] | {id, operation_type, updated_at}'
```

写入提取、归并和综合问答都通过 J1900 的 Magpie 网关调用 `auto/glm-5.4`。单次归并限时 240 秒，
`HINDSIGHT_API_CONSOLIDATION_LLM_MAX_RETRIES=0`
关闭单次调用内部的重试。归并层默认每批尝试 3 次，对可拆分的错误改用更小批次。

Athena 上旧的 `/usr/local/lib/systemd/system/podman-hindsight.service.d/50-consolidation-model.conf`
仍会向运行时环境文件追加归并设置。依据
[Podman 6.1.4 环境变量优先级](https://docs.podman.io/en/v6.1.4/markdown/podman-run.1.html#environment)，
`hindsight.nix` 显式传入的主模型和归并模型优先于该文件。更换两者时只需改一处 `llmModel`。

Athena 的 Nix 配置将 `HINDSIGHT_API_WORKER_ID` 固定为
`athena-hindsight`。容器重建时会回收此前由该标识领取的未完成作业，见
[Hindsight 作业恢复实现](https://github.com/vectorize-io/hindsight/blob/v1.1.0/hindsight-api-slim/hindsight_api/worker/poller.py#L1480)。按操作单独设置模型的依据见
[Hindsight 模型文档](https://hindsight.vectorize.io/developer/models)。

- `omp` 库的归并批次大小当前为 4，重启后仍保留。可按需调回默认的 8。

  ```bash
  curl -fsS -X PATCH -H 'Content-Type: application/json' \
    -d '{"updates":{"consolidation_llm_batch_size":4}}' "$BANK/config" \
    | jq '.config.consolidation_llm_batch_size'
  ```

  覆盖写入库配置，重启后仍然生效。撤销时向同一接口发送
  `{"updates":{"consolidation_llm_batch_size":null}}`，确认响应的 `overrides`
  中已移除该字段。[Hindsight 配置实现](https://github.com/vectorize-io/hindsight/blob/v1.1.0/hindsight-api-slim/hindsight_api/config_resolver.py#L145-L153)

- 旧容器使用其他 worker 标识时，重启无法自动收回它的作业。同一库的归并和同一文档的写入分别串行，旧作业会挡住后继任务。用
  `journalctl -u podman-hindsight`
  核对 worker 的启停记录和作业更新时间。仅在确认原 worker 已退出、作业仍停在 `processing`
  时取消它。以下命令保留作业记录和已提交的数据。

  ```bash
  curl -fsS -X DELETE "$BANK/operations/$operation_id"
  ```

  同一范围的归并已有 `pending` 作业时，让它接手。没有后继作业时用 `POST /operations/{id}/retry`
  重排原任务。对有父作业的写入，先核对父作业的 `child_operations`，再对父作业调用
  `retry`，只重排未完成的子任务。用 `llm-requests?operation=consolidation&provider=openai`
  核对实际模型和状态。结合 `progress`、 `pending_consolidation` 与 `failed_consolidation`
  判断进度，新写入也会增加待归并数。

- `failed_consolidation` 大于 0：这些源记忆已永久失败，重新入队：

  ```bash
  curl -s -X POST -H 'Content-Type: application/json' -d '{}' "$BANK/consolidation/recover"
  ```

- 日志出现 `DataError: different vector dimensions 384 and 0`，调用栈在
  `insert_observation`：观察结论的 HNSW 索引（`idx_mu_emb_obsv_*`）损坏，表里的数据没问题。在 athena 上进入容器里的 psql 重建它，`CONCURRENTLY`
  不阻塞读写：

  ```bash
  sudo podman exec -it hindsight /home/hindsight/.pg0/installation/18.1.0/bin/psql \
    -h /tmp -p 5432 -U hindsight -d hindsight -W
  REINDEX INDEX CONCURRENTLY public.idx_mu_emb_obsv_24d1a730d91c4c26;
  ```

  密码在容器内的 `/home/hindsight/.pg0/instances/hindsight/instance.json`，不要写进仓库。

- 网关返回 429（Codex 周窗口用满）：Hindsight 把归并和写入提取作业都停放，`next_retry_at`
  是额度重置时间，日志有 `deferred until provider quota resets`。在 J1900 执行 `magpie quota reset`
  之后 Hindsight 不会自己恢复，要对每个停放作业清除等待时间：

  ```bash
  curl -s -X POST -H 'Content-Type: application/json' -d '{}' "$BANK/operations/<operation_id>/retry"
  ```

  2026-11-24 实测：归并每小时约处理 800 条记忆，每 100 条约消耗 47 万 token（输入、输出与缓存读取合计）。

  2026-12-25 Astra 额度用尽，服务端整体换成
  `auto/glm-5.4`。换模型不会清掉已停放作业的等待时间，仍要逐个 `retry`。

  同日 Athena 切到 system-68 后实测：启动自检通过；重排的 31 个写入提取作业到 16:36 全部完成，没有作业失败，归并持续运行。GLM-5.4 明显慢于 Astra：切换后头 10 分钟 100 次调用里 92 次成功，单次中位数约 55 秒、最长 278 秒，消耗约 91 万 token，其中推理占四成；8 次撞到 Zhipu 账户速率限制（HTTP
  429，代码 1302），都由调用层重试后成功。一个大写入块第一轮 4 次都超过 LLM 调用超时（实测约 120 秒），作业层重试后第二轮用 211 秒完成。

  遇到这种超时，调大
  `HINDSIGHT_API_LLM_TIMEOUT`（对写入提取生效）。若更在意速度和额度，`HINDSIGHT_API_RETAIN_LLM_REASONING_EFFORT=low`
  让写入提取快约 3 倍、输出 token 约三分之一，但同一段文本抽出的事实更少：2026-12-25 对约 4,000
  token 的文档实测，默认 109 条，`low` 65–71 条。`medium` 与默认的差别不稳定。

## 回滚

要恢复容器默认共享内存上限，移除 `--shm-size=1g`
后重新部署 Athena。数据卷保留，但新建库可能再次因共享内存不足失败。

回滚模型时先用 `agy-astra models` 确认目标 ID 仍在网关目录中，再将 `hindsight.nix` 的 `llmModel`
改为该 ID，重新部署 Athena 并按[验证步骤](#验证)核对请求记录。只回滚归并时可单独设置
`HINDSIGHT_API_CONSOLIDATION_LLM_MODEL`。2026-12-25 之前的模型是 `codex/gpt-6.3-astra`，它使用 Codex
订阅，额度耗尽会停放作业。

1. athena 侧：`sudo systemctl stop podman-hindsight`（数据卷保留；彻底清除
   `sudo podman volume rm hindsight-data`）。
2. 从 nix 移除：删除 `hosts/olympians-athena/hindsight.nix` 及 `default.nix` 的 import 后 rebuild。
3. artemis 回退：从版本历史恢复旧 Darwin Hindsight 模块、Compose 文件和工具声明后再部署；omp
   `apiUrl` 改回 `http://localhost:8888`（旧卷未删时数据仍在）。
4. omp 配置回滚：编辑用户级 `~/.omp/agent/config.yml`，删除 `memory`/`hindsight` 段（或
   `memory.backend` 改回 `off`）即恢复无记忆状态。
5. 只回滚写入策略：`hindsight.autoRetain` 改回 `true`，重开 omp 会话；夜间任务执行
   `systemctl --user disable --now omp-memory-distill.timer`，macOS 上删掉模块里的 launchd
   声明后重新部署。

## 相关文件

- `hosts/olympians-athena/hindsight.nix`：容器服务、运行时 key 文件与端口声明
- `hosts/olympians-athena/default.nix`：import 上者
- `modules/nixos/desktop/virtualisation.nix`：podman 后端（全桌面主机共用）
- `home/base/tui/omp-memory-distill/`：夜间蒸馏的脚本、提示词、输出结构和用户级定时器
- `hosts/_shared/preservation.nix`：把 `~/.local/state/omp-memory-distill` 放进持久化目录
