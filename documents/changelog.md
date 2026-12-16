# 变更记录

按月浏览配置变更；每个月的文件保留完整历史条目，按日期倒序排列。当前配置行为、使用方法和回滚步骤见记录关联的专题文档。

## 最近变更

2026-12-16：

- [Athena Hindsight 扩大共享内存并恢复归并队列](./changelog/2026-12.md#hindsight-shm-queue)
- [Magpie 关闭七个入口，Athena Hindsight 统一用 GPT-6.3 Astra](./changelog/2026-12.md#magpie-hindsight-astra)
- [agy-astra 启动时读取 Magpie 模型目录](./changelog/2026-12.md#agy-astra-models)
- [三台工作站统一 agy 和 agy-astra 的自动批准设置，关闭 Tern 自动 ACP](./changelog/2026-12.md#agy-tern-permissions)

2026-12-14：

- [全仓架构精简、跨平台去重、NixPak 收紧与文档测试收口](./changelog/2026-12.md#architecture-cleanup-2026-12-14)
- [优化 Fcitx5 与 Squirrel 输入法前端外观、交互与自动部署](./changelog/2026-12.md#fcitx5-frontend-polish)
- [Fcitx5 首项高亮贴齐候选窗左边框](./changelog/2026-12.md#fcitx5-flush-highlight)
- [Apollo 的 Tern 隐藏 OMP 实时计时器](./changelog/2026-12.md#tern-hide-omp-timers)
- [OMP 角色在 GLM 5.4 和 GPT-6.3 Astra 之间回退](./changelog/2026-12.md#omp-dual-model-roles)
- [Fcitx5 候选窗改用霞鹜文楷屏幕阅读版](./changelog/2026-12.md#fcitx5-wenkai)
- [修正 Vaultwarden TOTP 同步与密文校验](./changelog/2026-12.md#vaultwarden-totp-sync)
- [Apollo 的 Antigravity CLI 默认自动批准编辑和工具调用](./changelog/2026-12.md#agy-user-permissions)
- [Fcitx5 使用深色圆角候选窗和柔粉高亮](./changelog/2026-12.md#fcitx5-mocha-pink)
- [Linux 版 Tern 改用应用内自动更新](./changelog/2026-12.md#tern-linux-auto-update)
- [恢复重启后缺失的部署检出，增加部署模式回归检查](./changelog/2026-12.md#deploy-recovery)

2026-12-12：

- [精简 TOTP 顶栏为锁图标，新增悬浮滚动列表、内联 ✔ 反馈与自动复制粘贴](./changelog/2026-12.md#totp-hover-panel-auto-paste)
- [集中主机与密钥配置，分开测试、构建和切换](./changelog/2026-12.md#host-registry-deployment)
- [修复微信（Wayland）与 Chrome（XWayland）剪贴板锁死与图片粘贴问题](./changelog/2026-12.md#wechat-chrome-wayland-clipboard)
- [Voiceless 顶栏悬停显示彩色面板，左键打开详情](./changelog/2026-12.md#voiceless-hover)
- [SSH 别名改走 Tailnet 固定地址，J1900 安装 Tailscale](./changelog/2026-12.md#tailnet-ssh-aliases)
- [J1900 的 Magpie 升级到 0.1.6280](./changelog/2026-12.md#j1900-magpie-0-1-6280)
- [恢复 Orca 并接入 Antigravity CLI](./changelog/2026-12.md#orca-antigravity-cli)
- [Zed 的 Rust 解析与跳转改用 devShell 启动器](./changelog/2026-12.md#zed-rust-analyzer-launcher)
- [Artemis 的免密切换规则改由 Nix 声明](./changelog/2026-12.md#artemis-passwordless-switch)

2026-12-11：

- [Apollo 与 Artemis 的 OMP 升级到 19.5.0 并加入试点白名单](./changelog/2026-12.md#omp-upgrade-19-5-0)
- [Athena 的 OMP 白名单加入 Google AI Ultra 试点登录](./changelog/2026-12.md#omp-google-ai-ultra-whitelist)

2026-12-10：

- [Noctalia 的 Voiceless 附着面板增加听写控制](./changelog/2026-12.md#noctalia-voiceless-quick-controls)
- [Noctalia 附着面板的长行不再折行或截断](./changelog/2026-12.md#noctalia-panels-long-lines)
- [Voiceless 输入法桥接单独钉到 5b05c96，新增手动打字统计](./changelog/2026-12.md#voiceless-bridge-manual-typing-stats)

2026-12-08：

- [Noctalia 顶栏新增 Voiceless 小组件与附着面板](./changelog/2026-12.md#noctalia-voiceless-widget-panel)

2026-12-07：

- [Apollo 与 Athena 的 CUDA C++ 开发环境](./changelog/2026-12.md#cuda-development-environment)
- [artemis FlClash 导入 J1900 完整融合配置](./changelog/2026-12.md#artemis-full-mihomo)
- [artemis 移除 CC Switch](./changelog/2026-12.md#artemis-drop-cc-switch)
- [artemis 恢复常用应用，补 Go 工具链和 Magpie 桌面端](./changelog/2026-12.md#artemis-restore-apps)

2026-12-06：

- [Noctalia 顶栏新增 TaiL 小组件与附着面板](./changelog/2026-12.md#noctalia-tail-widget-panel)
- [artemis 精简软件并统一声明应用集合](./changelog/2026-12.md#artemis-app-cleanup)
- [Tern 改由 Home Manager 提供并保留固定启动入口](./changelog/2026-12.md#artemis-tern-home-manager)

2026-12-05：

- [athena 的 rEFInd 重启验收与旧 systemd-boot 清理](./changelog/2026-12.md#athena-refind-reboot-cleanup)

2026-12-04：

- [athena 改用 rEFInd，引导链公共部分抽到 hosts/_shared/refind.nix](./changelog/2026-12.md#athena-refind-boot-chain)
- [去掉“sudo 密码明文不得出现在对话、文档或记忆”的代理规约](./changelog/2026-12.md#drop-sudo-password-plaintext-rule)

2026-12-03：

- [apollo 的 sudo 密码接入 agenix，代理改用 activate-apollo.sh 自行切换](./changelog/2026-12.md#apollo-sudo-password-secret)
- [Niri 与 AeroSpace 的 3 号与 5 号工作区对调：代码编辑器到 3 号，文档到 5 号](./changelog/2026-12.md#niri-swap-code-docs)
- [Zed 的 ESLint 语言服务器改用 nixpkgs 预编译包并托管 settings.json](./changelog/2026-12.md#zed-eslint-language-server)
- [重整 apollo 引导链：rEFInd 三图标、generation 子菜单与 2 秒超时](./changelog/2026-12.md#apollo-refind-boot-chain)
- [全部 secret 软链到 ~/.secrets 并接入 BoxLite API key](./changelog/2026-12.md#secrets-links-boxlite)

2026-12-01：

- [Athena Hindsight 归并改用 GPT-5.6 Sol](./changelog/2026-12.md#hindsight-consolidation-sol)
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
| [2026-12](./changelog/2026-12.md) | 12-01 至 12-16 |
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
