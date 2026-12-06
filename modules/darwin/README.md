# Darwin 系统模块

这个目录存放 nix-darwin 的系统级模块。

## 主要文件

- `default.nix`: Darwin 模块入口
- `apps.nix`: macOS 应用
- `nix-core.nix`: Nix 基础配置
- `security.nix`: 安全设置
- `ssh.nix`: SSH 配置；[入站登录与系统默认文件恢复](../../documents/darwin-ssh.md)
- `system.nix`: 系统设置
- `users.nix`: 用户设置
- Darwin 使用真实 nixpkgs 包，不再以 `emptyDirectory`
  替换不兼容包，也不覆盖 direnv 构建；共享 overlays 仍按原机制追加。`ncdu`
  使用上游包，GDB 在编辑器调用方限定为 Linux。

`nix.enable = false` 保留给外部安装管理的 Nix daemon（artemis 当前为 Lix）；无效的 `nix.settings` /
`nix.extraOptions` 已移除，每周自定义 launchd
GC 保留。访问 token 的 daemon 配置需要由外部安装管理，仓库不再宣称 nix-darwin 会写入它。

Artemis 由主机模块在登录时启动现有 Colima
profile；旧容器、镜像和卷已清空，Hindsight 服务由 Athena 提供。Homebrew 应用由 Nix 声明，部署时关闭自动更新和升级，`cleanup = "uninstall"`
删除声明外的软件、保留个人数据。QQ、网易云和 Type4Me 直接由 Nix 包提供。应用集合、独立工具的维护边界和回滚见
[artemis 磁盘清理与应用纳管](../../documents/darwin-disk-cleanup.md)。

## Artemis 的 FlClash

Artemis 通过 Homebrew 的官方 `chen08209/tap/flclash` 安装到 `/Applications/FlClash.app`。J1900 的
`新增订阅` 和 `SELOM` 地址由 agenix 解密到 `/run/agenix/flclash-subscriptions`，供 `vitus`
读取。两份订阅已导入 FlClash。0.9.4 把订阅列表保存在
`~/Library/Application Support/com.follow.clash/` 的 `database.sqlite`，配置文件在
`profiles/`；重装或升级应用不会丢，删除这个目录才需要重新导入。

需要重新导入时，在 Artemis 运行以下命令，再在 FlClash 的「配置 → 添加 → 链接」切到批量模式并粘贴。

```bash
jq -er '.["新增订阅"], .SELOM' /run/agenix/flclash-subscriptions | /usr/bin/pbcopy
```

两份配置各自从原订阅地址更新。第一次开启 TUN 时，FlClash 会请求管理员授权。系统回退用
`sudo -H /run/current-system/sw/bin/darwin-rebuild --rollback`。已导入的订阅可在应用「配置」页管理。

[FlClash 官方发布](https://github.com/chen08209/FlClash/releases/tag/v0.9.4)

更完整的 nix-darwin 说明见官方 [nix-darwin](https://github.com/nix-darwin/nix-darwin) 仓库和
[选项手册](https://nix-darwin.github.io/nix-darwin/manual/)。
