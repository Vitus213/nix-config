# ActivityWatch 与 tailctl 时间记录

本文说明 apollo 等 niri 桌面当前的实时时间记录：tailctl（TaiL
v2）采集、aw-server-rust 存储、终端看板与 Noctalia 顶栏小组件查看。配置入口
`home/linux/gui/base/timetrack.nix`，flake input `tailctl` 指向 <https://github.com/Vitus213/TaiL>。

## 组件与职责

| 组件                           | 来源                                                           | 运行方式                                              | 作用                                                                               |
| ------------------------------ | -------------------------------------------------------------- | ----------------------------------------------------- | ---------------------------------------------------------------------------------- |
| `tailctl`（采集器）            | `tailctl.packages.<system>.default`                            | 用户服务 `tailctl.service`，`BindsTo=niri.service`    | 订阅 niri `EventStream` 与 `ext-idle-notify` v2，把窗口/AFK 区间写入 ActivityWatch |
| `aw-server`                    | `pkgs.aw-server-rust`（Home Manager `services.activitywatch`） | 用户服务 `activitywatch.service`，随 `default.target` | REST API（127.0.0.1:5600）+ SQLite + 内置 Web UI                                   |
| `tailctl`（看板）              | 同一二进制                                                     | `Mod+T` 打开 kitty 运行，`tailctl status` 一次性文本  | ratatui 终端界面，仅通过 REST 读取                                                 |
| `tail.luau`、`tail-panel.luau` | Noctalia 本地插件 `vitus/desktop`                              | 随 Noctalia 常驻，悬停图标弹出面板                    | 顶栏显示今日活跃时长；面板显示应用占比环形图、专注占比、Token 用量与应用排行       |

采集器依赖 niri 会话导入到 systemd 用户环境的 `NIRI_SOCKET` 与 `WAYLAND_DISPLAY`；服务单元用
`ConditionEnvironment` 守卫，登录后由 `niri.service`
拉起，niri 退出时一起停止。NixOS 层没有 ActivityWatch 模块，Home Manager 锁定版本提供
`services.activitywatch`，其默认包是 Python 组合 `activitywatch`，这里显式换成 `aw-server-rust`。

数据目录 `~/.local/share/activitywatch/` 已加入 `hosts/_shared/preservation.nix`；数据库是
`aw-server-rust/sqlite.db`，标题明文落盘，只监听本机回环地址。

## 记录口径

- 事件流到达即切段：窗口焦点变化、标题变化、焦点清空（锁屏、启动器、overview、空工作区记为
  `app=""`）。每 10 秒心跳延长当前事件，退出前裁到最后时刻。
- 空闲阈值
  `services.tailctl.idleSeconds = 180`，与 hypridle 关闭键盘背光的 listener 对齐；AFK 从通知到达时刻回溯 180 秒，撤回此前推测的活跃尾段。锁屏（20 分钟）与熄屏（20 分 30 秒）仍由 hypridle 负责，见
  [上级目录说明](../home/linux/gui/base/README.md#空闲策略)。
- 挂起或时钟跳变时截断到已知时刻，唤醒后保持 AFK 直到检测到新输入。
- 看板的“活跃时长”= 窗口事件 ∩ not-afk，跨日按本地日历午夜裁剪；事件重叠时 AFK 优先。

当前锁文件选用 tailctl `0.5.1` 和 aw-server-rust `0.14.2`。tailctl 对窗口与 AFK 都使用 `/events`
显式 ID upsert。采用这个写法的原因是旧版 aw-server-rust `0.13.2` 的 `heartbeat`
端点曾按最大 endtime 改写行，同一 endtime 的多条区间会被一起覆盖。

## 使用

```bash
tailctl                       # 今天，1 秒刷新
tailctl --date 2026-11-30    # 指定日期
tailctl --host athena --server http://athena:5600   # 看其他主机的 bucket
tailctl status                # 一次性摘要
```

看板按键：`j/k` 选择、`←/→` 切换日期、`t` 今天、`r` 刷新、`/` 搜索、`s` 排序、`?` 帮助、 `q`/`Esc`
退出。顶栏 `LIVE recording` 为正在记录，`LIVE idle` 为空闲，`collector stale/offline`
表示采集器超过 30/120 秒没有心跳，`STALE` 表示服务器请求失败（保留上一帧数据）。ActivityWatch Web
UI 在 <http://127.0.0.1:5600>。

看板参照 htop 的默认配色与信息密度：`Day[|||||||  2h17m/9h08m]`
式括号计量条（绿色活跃、蓝色空闲）、黑字绿底的表头（排序列反白）、黑字青底的选中行、底部青色功能键栏（按键白字黑底嵌入）；青色表示计量文字与一小时以内的时长，绿色表示一小时以上，当前小时/当天反白。布局随终端尺寸切换：宽 ≥
100 列且高 ≥
24 行为完整看板——顶部 24 个小时计量条（每行 8/6/4 个，标题标注峰值时段）、中部“应用 | 选中应用的窗口标题 | 当前焦点”三栏、底部最近 7 天计量条；宽 ≥
90 列退化为“应用 | 焦点”两栏；更窄为上下堆叠，只保留应用列表与底部焦点。顶栏左侧是应用数、首次活跃时刻与专注占比，右侧是活跃/空闲时长与主机名。小时分布由 ActivityWatch 查询返回的活跃区间按本地小时切分，冲突回退路径在区间扫描时同步累计；窗口标题每 10 秒、周视图每 30 秒各发一次附加查询，1 秒刷新只读取主快照。

Noctalia 顶栏的 TaiL 小组件（`home/linux/gui/base/noctalia/plugins/desktop/tail.luau`）每 10 秒刷新今日活跃时长。悬停预览应用排行、专注占比和 Token 用量，左键或中键运行
`tailctl open` 打开或聚焦原生仪表盘，右键刷新。

### Codex 额度详情

套餐额度用尽且 Magpie 明确返回 `credits: true` 时，对应圆环显示
`Credits`。悬停可看原因与重置时间，右键详情同时显示套餐剩余 `0.00%`
和「可使用 Credits」。这只表示额外额度可用，无法据此判断余额或实际扣费。旧快照未提供标记时仍显示套餐比例，缺少的窗口显示「—」。

本机插件优先使用本地构建的 `tailctl`。远程手动刷新优先使用
`~/.local/bin/magpie`，避免 SSH 选到缺少该标记的旧版。回滚时同时还原本地 `tailctl` 和
`tail-quota.luau`。

左键点 Codex 额度环刷新，右键打开详情并刷新。两者和确认用卡后的查询都调用
`tailctl quota --refresh-codex`，通过 Magpie 读取最新额度。普通悬停仍复用短期缓存。刷新失败时详情标记缓存并禁用用卡。只有明确确认才会消耗卡片。

重置卡一行显示可用数量，上游未返回卡数时显示「—」，明确为零时显示「0 张」。仅有可用卡时展示到期信息。成功提示「已重置」约 3 秒后消失。回滚时一并恢复
`tail-quota.luau` 和 `tail-quota-sync.luau`，再还原本地 `tailctl`。

`tail-client.luau` 先请求本机 `http://127.0.0.1:5678/api/bar`，不可用时运行
`tailctl status --json`。 `tailctl donut` 把环形图写入插件数据目录的 `tail-donut.png`。锁定的
`0.5.1` 已提供这些命令，部署后无需另装用户版。插件仍依次查找
`~/.local/bin/tailctl`、`~/work/tail/target/release/tailctl` 和 `PATH`，已有本地副本优先。

## 验证

```bash
systemctl --user status tailctl.service activitywatch.service
tailctl status
tailctl status --json # 查看 PATH 中版本的摘要
curl -s -H 'Host: localhost' http://127.0.0.1:5600/api/0/buckets/ | jq 'keys'
journalctl --user -u tailctl.service -n 50
```

2026-12-01 在 apollo 的 niri
26.04 会话中先以临时端口 5666 实测：窗口切换与空工作区切换按事件时刻切段、10 秒心跳延长同一事件、SIGTERM 后当前事件裁到停止时刻；`tailctl`
常驻 RSS 约 5 MB，`aw-server-rust` 约 13 MB。部署为用户服务后，本机恢复键鼠输入时 `tailctl status`
从 `idle` 切到 `recording`，看板显示 `so.stencil.tern` / `zen`
的活跃时长与 AFK 交集；服务稳定运行无重启。期间修掉一个 Wayland 读取 `WouldBlock`
被当成致命错误导致服务反复重启的问题（TaiL `1599655`）。

部署状态：apollo 已于 2026-12-01 13:11 完成 `sudo nixos-rebuild switch --flake .#apollo`，`tailctl`
进入 `/etc/profiles/per-user/vitus/bin`，`Mod+T` 打开看板。同一次 switch 让
`hosts/_shared/preservation.nix` 里新增的 `.local/share/activitywatch` 首次生效：systemd 把
`/persistent/home/vitus/.local/share/activitywatch`
bind 到原路径，上午 03:34 起写在原目录的 SQLite 被挂载点盖住，aw-server-rust 提交报
`disk I/O error`、数据锁中毒后所有请求 503，`tailctl watch`
因写入失败退出并被 systemd 每 2 秒重启。13:44 已重启两个服务，数据库现在是
`/persistent/home/vitus/.local/share/activitywatch/aw-server-rust/sqlite.db`（从空库重新开始）。上午的数据仍在被盖住的原目录里，取回需要 sudo，步骤见
[preservation 常见错误](./fresh-nixos-preservation-deploy.md#运行中的系统新增-preservation-条目会遮蔽已有数据)。

## 回滚

停止记录：`systemctl --user stop tailctl.service`。彻底移除：删除 `timetrack.nix`、flake input
`tailctl` 与 preservation 条目后重新部署；`~/.local/share/activitywatch/` 需手动删除。旧 TaiL
v1（Hyprland + egui）保留在 TaiL 仓库 tag `v1-gui`，其数据目录 `~/.local/share/tail` 不受本次影响。

## 参考

- [TaiL 仓库与设计说明](https://github.com/Vitus213/TaiL)
- [Home Manager `services.activitywatch`（锁定版本）](https://github.com/nix-community/home-manager/blob/e101d9a9c6366e12006d2e540d8491b6396fe568/modules/services/activitywatch.nix)
- [nixpkgs `aw-server-rust` 0.14.2](https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/pkgs/applications/office/activitywatch/default.nix#L188)
- [niri IPC 事件类型 v26.04](https://github.com/YaLTeR/niri/blob/v26.04/niri-ipc/src/lib.rs)
- [aw-server-rust heartbeat 实现](https://github.com/ActivityWatch/aw-server-rust/blob/656f3c97b3b5fb9be96b9e3a60f52c9e5cfdaf67/aw-datastore/src/datastore.rs)
