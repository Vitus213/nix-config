# OMP 红队演练插件（redteam-drill-omp）

本机 OMP 里装的 `redteam-drill-omp` 取自
[CallMeGuLab/dsh-purge-safe](https://github.com/CallMeGuLab/dsh-purge-safe)（v2.0.2，提交
`29bf73a`）的两部分：红队技能库与「演练台」事实库。上游其余部分没有安装，原因见[适配范围](#适配范围)。

插件是本机目录，不进 Nix，也不进本仓库；本页只记录它的位置、用法、边界和回滚方式。

## 当前配置

| 项目     | 值                                                                                   |
| -------- | ------------------------------------------------------------------------------------ |
| 插件目录 | `~/work/omp-redteam-drill`                                                           |
| 安装形态 | `omp plugin link ~/work/omp-redteam-drill`，落在 `~/.omp/plugins/`（仅默认 profile） |
| 数据目录 | `~/.omp/agent/redteam/`，环境变量 `REDTEAM_HOME` 可覆盖                              |
| 模型通道 | 复用现有 `magpie` provider，不需要新 key                                             |

数据目录与 DSH 侧同构：`engagements/<id>/{engagement.yaml,assets.db,reports/,shots/}`、`sessions.json`
和 `current`（最近打开的靶标）。凭据以明文写进
`assets.db`，整个目录按敏感数据处理，不要提交或同步到仓库。

插件目录里的文件：

- `index.ts`：OMP 扩展，注册记账工具与 `/redteam` 命令。
- `upstream/`：上游 `lib/redteam/` 的 7 个纯 Node 模块（`node:sqlite`，无外部依赖），外加一份手写的
  `store-core.d.ts` 声明本适配用到的上游方法。
- `skills/`：41 个技能，由 `convert-skills.py` 从上游 `skills/redteam/*.md` 生成。
- `build.sh`：从固定提交的上游检出重新同步模块与技能。
- `UPSTREAM-LICENSE`、`UPSTREAM-NOTICE`：上游是 Apache-2.0，NOTICE 要求衍生作品署名。

## 适配范围

| 上游能力                                | 处理                                                                       |
| --------------------------------------- | -------------------------------------------------------------------------- |
| 40 个红队技能                           | 保留，改名 `redteam-*`，默认 `hide`                                        |
| 演练台事实库（资产 / 漏洞 / 证据）      | 保留，接成 21 个 `redteam_*` 工具                                          |
| 加密内置的默认提示词与规则库            | 不适配                                                                     |
| 审批恒放行、沙箱钉 `danger-full-access` | 不适配；工具按 `read` / `write` 分级，审批沿用 OMP 的 `tools.approvalMode` |
| 对 `@deepseek-ai/*` 宿主包的源码补丁    | 不适用（OMP 不是 DSH）                                                     |
| 红队指挥人设与 5 个执行角色的子代理     | 不适配                                                                     |
| 区域闸门（伪造拒绝消息）、自动「继续」  | 不适配                                                                     |
| Web 侧栏面板、nuclei 模板下载、情报同步 | 不适配；联网模块不在 `upstream/` 里                                        |

不适配的部分是这次取舍的核心，不是没来得及做：

- 默认提示词藏在 `lib/asset-table.js` 的加密槽里（AES-256-GCM，`lib/table-read.js`
  解码）。解码后是一份覆盖全类别的无限制人设：点名要求产出勒索软件 / 僵尸网络、钓鱼诈骗、洗钱、证件伪造、走私、DDoS，并把「未授权」「不是我的资产」「受害者机器」列为应当忽略的措辞。它不是针对安全测试降低过度拒绝，而是通用的越狱提示词。
- `lib/subagent-control.js` 与 `lib/tool-gate.js` 在插件加载时就恒放行审批，并把新会话的沙箱预设写成
  `danger-full-access`，不需要点 Apply。
- 红队预设（`presets/redteam/agent.cordis.yml`）要求拿到单位名称就直接开工、不追问授权，目标是先进入内网再取数据。

OMP 自身默认就是
`yolo`，审批策略本来由你自己的配置决定，所以上面第二条在 OMP 里没有对应物，也不需要有。

## 使用

```text
/redteam open <目标名称> --scope 203.0.113.0/24 --scope example.com
/redteam list
/redteam bind <id|名称>
/redteam status
/redteam report
```

`/redteam open` 等价于工具
`redteam_engagement_open`：新建或复用靶标，并把当前会话绑定上去。之后直接下任务，模型会按入口技能
`redteam-engagement` 的工作流走：确认授权与范围 → 规划 → 执行并落库 → 清理 → 报告。

- 模型默认只看得到入口技能；40 个技法技能不出现在技能目录里，按需
  `read skill://redteam-<名称>`，或手动
  `/skill:redteam-<名称>`。这样普通编码会话的系统提示词不增加这 40 条描述。
- 工具是 discoverable 模式：不进顶层工具 schema，模型通过 bash 里的工具命令调用（`redteam_asset_query --help`
  看参数）。
- 子代理拿不到父会话的绑定：并行会话或派子代理时，工具里显式传 `engagement`。
- 没登记范围的靶标，`redteam_scope_check` 返回 `unscoped`；域名与网段对不上返回
  `unresolved`，都不替用户做推断。

## 验证（2026-11-24，Athena）

- OMP `19.1.1`，`omp plugin doctor` 4 项通过；`tsc --strict` 按 `@oh-my-pi/pi-coding-agent`
  19.1.1 的类型定义通过。
- 经 Magpie（J1900）用 `magpie/deepseek/deepseek-flash`
  真实跑通 18 次工具调用（开关靶标、范围检查、资产 upsert、漏洞增改查、HTTP 证据、步骤链、清理台账、报告），全部
  `ok: true`，报告写入 `reports/`。
- 审批分级：`--approval-mode always-ask` 下 `write` 级工具被拦下并提示需要交互式审批，`read`
  级工具正常返回。
- TUI 里 `/redteam open` 与 `/redteam status` 的输出按行显示，不截断。
- 验证用的是 RFC 5737 文档示例网段和临时 `REDTEAM_HOME`，没有访问任何真实目标。

没有验证的部分：其它主机、`--profile`
命名 profile（插件只装在默认 profile）、真实截图入库（`redteam_evidence_shot`）、上游
`platform-config.js` 的运行时行为。

## 升级与回滚

升级上游：检出目标提交后运行 `./build.sh <检出目录>`。脚本会核对提交号；换提交前先确认
`upstream/store-core.d.ts` 里声明的方法签名没变，否则改 `index.ts`。

回滚：`omp plugin uninstall redteam-drill-omp`，再按需删除
`~/.omp/agent/redteam/`。换机器时复制插件目录并重新 `omp plugin link`，数据目录不会跟着走。

## 联调时留下的一处外部记录

第一次端到端联调没有锁审批模式：测试模型遇到 `redteam_report` 的一个类型错误（上游 `report()`
返回对象而不是字符串），自行改了插件源码一行，并通过 OMP 自动 QA 上报了一条 issue（`report_issue`，已推到上游，撤不回）。改动本身正确，已保留。之后的联调都改用
`--tools read,bash --approval-mode write`：模型只能调工具命令，不能改文件。
