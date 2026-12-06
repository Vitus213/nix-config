# nix 自动垃圾回收（gc）策略

本仓库覆盖 NixOS 与 nix-darwin 双端。两端都每周回收不可达路径，系统代际的保留方式不同。

## 当前配置

| 端                      | 入口                          | 行为                                                                                            |
| ----------------------- | ----------------------------- | ----------------------------------------------------------------------------------------------- |
| NixOS                   | `modules/nixos/base/nix.nix`  | 每周自动 gc，`--delete-older-than 7d`；`auto-optimise-store = true`                             |
| nix-darwin 用户 profile | `modules/darwin/nix-core.nix` | `launchd.user.agents."nix-gc"`：每周日 03:00 执行 `nix-collect-garbage --delete-older-than 7d`  |
| nix-darwin 系统代际     | `modules/darwin/nix-core.nix` | `launchd.daemons."nix-gc-system"`：每周日 03:30 以 root 保留最近 3 个系统代际，再回收不可达路径 |

NixOS 和 Darwin 用户 profile 按 7 天清理旧代际；Darwin 系统代际按个数保留。例如一周内连续切换 10 次系统，按天清理会留下这些代际，`--delete-generations +3`
则只保留最近 3 个。Nix 始终保护当前激活的代际；若当前代际不在最新 3 个中，也会额外保留。

## 为什么 darwin 不用 nix.gc 模块

artemis 由外部安装的 Lix daemon 管理 Nix（`nix.enable = false`）。nix-darwin 的 `nix.gc.automatic`
要求启用其 Nix 管理，因此改用独立的 launchd 定时任务，rebuild 后注册生效。仓库不通过 `nix.settings`
管理这个外部 daemon，daemon 设置由外部安装管理。

## 为什么 darwin 需要 root 级任务

nix-darwin 的 system
profile 归 root。用户任务无法删除其旧代际（[nix-darwin#237](https://github.com/nix-darwin/nix-darwin/issues/237)），这些代际仍会引用完整系统闭包。

系统任务执行 `nix-env -p /nix/var/nix/profiles/system --delete-generations +3`，成功后再执行
`nix-collect-garbage`。用户 profile 保留独立的 7 天清理策略；两个任务的计划启动时间相隔 30 分钟，GC 锁负责串行化实际回收。

构建临时目录不由任务清理：daemon 被中断时留下的 `/nix/var/nix/builds/nix-<pid>-*`
不属于任何闭包，GC 不会回收它们，artemis 上曾因此留下 21
GiB。目录的修改时间只反映直接子项的增删，不能证明没有构建在使用它，所以只在人工确认后删除。

## macOS 应用管理保护

macOS 不允许 Nix daemon 修改或删除 store 里带签名的 `.app` 包。经 daemon 的 GC 遇到这类死路径时会报
`chmod … Operation not permitted`
并中止，此后的路径不再回收；已注销的路径会留在磁盘上，不再出现在数据库里（[nix-darwin#1161](https://github.com/LnL7/nix-darwin/issues/1161)）。两个每周任务因此只能回收旧代际和不含应用的路径。

需要彻底回收时，在具有完全磁盘访问权限的会话里绕过 daemon，直接操作真实 store；先确认没有构建在运行：

```bash
sudo nix-collect-garbage --store local --delete-older-than 7d
```

`--store local` 才是 `/nix/store` 和 `/nix/var/nix/db`。不要写成 `local?root=/nix/store`：`root`
是所有目录的前缀，那会指向 `/nix/store/nix/store` 和另一份数据库。

如果 GC 中止后留下孤儿目录，用
`sudo sqlite3 -readonly /nix/var/nix/db/db.sqlite 'select path from ValidPaths'` 与 `/nix/store`
的条目对比后再删除，不要凭目录名判断。

## 手动操作

```bash
# 立即按策略清理系统代际，成功后回收不可达路径
sudo /nix/var/nix/profiles/default/bin/nix-env -p /nix/var/nix/profiles/system --delete-generations +3 &&
  sudo /nix/var/nix/profiles/default/bin/nix-collect-garbage

# 清理用户 profile 中 7 天前的旧代际，再回收不可达路径
nix-collect-garbage --delete-older-than 7d

# 保留所有代际，只回收不可达路径
nix-store --gc

# 构建临时目录：先确认没有构建在运行，也没有进程打开其中的文件，再删除具体目录
pgrep -fl 'nix (build|shell|develop)|darwin-rebuild'
sudo lsof | grep '/nix/var/nix/builds'
sudo rm -rf "/nix/var/nix/builds/<目录名>"
```

`result` 和 direnv 注册的 GC 根仍会保留其引用的闭包。移除不再需要的 `result` 或
`.direnv/flake-inputs/` 链接后，再执行 GC 才能回收对应路径。

## 验证

- 用户任务：rebuild 后用 `launchctl print gui/$(id -u)/org.nixos.nix-gc` 检查，每周日 03:00 运行。
- 系统任务：用 `sudo launchctl print system/org.nixos.nix-gc-system` 检查，每周日 03:30 运行。
- 立即触发系统清理：`sudo launchctl kickstart -k system/org.nixos.nix-gc-system`，日志位于
  `/Library/Logs/org.nixos.nix-gc-system.stdout.log` 和同目录的 `.stderr.log`。
- 保留结果：用 `nix-env -p /nix/var/nix/profiles/system --list-generations`
  核对最新 3 个代际及当前激活代际。
- 干跑：`nix store gc --dry-run`。
- 实测（2026-10-01，artemis）：手动执行 `nix-collect-garbage --delete-older-than 7d`
  删除 4579 个死路径，释放 14.5 GB， `/nix/store` 由 49G 降至 34G。
- 实测（2026-12-06，artemis）：系统任务把 6 个系统代际删到 3 个；daemon 回收在旧应用包处被应用管理保护中止，随后在 ssh 会话里用
  `--store local` 删除 3997 个路径，释放 9.6 GiB，store 条目与数据库一致。
