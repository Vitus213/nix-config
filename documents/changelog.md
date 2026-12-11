# 变更记录

按月浏览配置变更；每个月的文件保留完整历史条目，按日期倒序排列。当前配置行为、使用方法和回滚步骤见记录关联的专题文档。

## 最近变更

2026-12-12：

- [恢复 Orca 并接入 Antigravity CLI](./changelog/2026-12.md#orca-antigravity-cli)
- [Zed 的 Rust 解析与跳转改用 devShell 启动器](./changelog/2026-12.md#zed-rust-analyzer-launcher)

2026-12-10：

- [Noctalia 的 Voiceless 附着面板增加听写控制](./changelog/2026-12.md#noctalia-voiceless-quick-controls)
- [Noctalia 附着面板的长行不再折行或截断](./changelog/2026-12.md#noctalia-panels-long-lines)
- [Voiceless 输入法桥接单独钉到 5b05c96，新增手动打字统计](./changelog/2026-12.md#voiceless-bridge-manual-typing-stats)

2026-12-08：

- [Noctalia 顶栏新增 Voiceless 小组件与附着面板](./changelog/2026-12.md#noctalia-voiceless-widget-panel)

2026-12-06：

- [Noctalia 顶栏新增 TaiL 小组件与附着面板](./changelog/2026-12.md#noctalia-tail-widget-panel)

2026-12-03：

- [apollo 的 sudo 密码接入 agenix，代理改用 activate-apollo.sh 自行切换](./changelog/2026-12.md#apollo-sudo-password-secret)
- [Niri 与 AeroSpace 的 3 号与 5 号工作区对调：代码编辑器到 3 号，文档到 5 号](./changelog/2026-12.md#niri-swap-code-docs)
- [Zed 的 ESLint 语言服务器改用 nixpkgs 预编译包并托管 settings.json](./changelog/2026-12.md#zed-eslint-language-server)
- [重整 apollo 引导链：rEFInd 三图标、generation 子菜单与 2 秒超时](./changelog/2026-12.md#apollo-refind-boot-chain)
- [全部 secret 软链到 ~/.secrets 并接入 BoxLite API key](./changelog/2026-12.md#secrets-links-boxlite)

2026-12-01：

- [代理规约：允许自行 rebuild 并切换当前主机](./changelog/2026-12.md#agent-autonomous-rebuild)
- [Slack 主进程剪贴板写入改走 data-control，避免无焦点写入后永久粘贴缓存](./changelog/2026-12.md#slack-wayland-clipboard)
- [tailctl 看板改为 htop 风格：括号计量条、绿底表头、青底功能键栏](./changelog/2026-12.md#tailctl-htop-style)
- [preservation 新增目录在首次 switch 时遮蔽 ActivityWatch 数据](./changelog/2026-12.md#preservation-shadowed-activitywatch)
- [tailctl 看板按终端尺寸切换布局，宽屏增加小时时间轴、标题明细与 7 天概览](./changelog/2026-12.md#tailctl-wide-dashboard)
- [2026-12 审计落地：共享桌面 profile、按月 changelog、只读 CI 与主题字体单一来源](./changelog/2026-12.md#config-audit-2026-12-architecture)

## 按月查阅

### 2026 年

| 月份                              | 记录日期       |
| --------------------------------- | -------------- |
| [2026-12](./changelog/2026-12.md) | 12-01 至 12-10 |
| [2026-11](./changelog/2026-11.md) | 11-03 至 11-30 |
| [2026-10](./changelog/2026-10.md) | 10-01 至 10-30 |
| [2026-09](./changelog/2026-09.md) | 09-08 至 09-30 |
| [2026-08](./changelog/2026-08.md) | 08-12 至 08-29 |
| [2026-07](./changelog/2026-07.md) | 07-03 至 07-25 |
| [2026-06](./changelog/2026-06.md) | 06-21 至 06-30 |

## 新增记录

新增配置变更写入 `documents/changelog/YYYY-MM.md` 的当月文件，沿用 `## YYYY-MM-DD` 日期与
`### 变更主题`
层级，按日期倒序追加到对应日期下。记录影响范围、配置入口、实际验证和部署状态，并链接到专题文档；不要把正文继续堆回本索引。

跨月时创建新的月份文件，在上表加入入口，并更新相邻月份导航；本页最近变更只保留少量标题链接。月份文件位于下一层目录：专题文档链接使用
`../topic.md`，仓库其它目录使用 `../../path`。
