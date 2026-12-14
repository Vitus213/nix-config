# Darwin 系统模块

这个目录存放 nix-darwin 的系统级模块。

## 主要文件

- `default.nix`: Darwin 模块入口
- `apps.nix`: macOS 应用与 Homebrew（默认 `autoUpdate`/`upgrade` 关闭）
- `nix-core.nix`: Nix 基础配置
- `security.nix`: GnuPG 安全设置
- `ssh.nix`: SSH 服务与入站认证策略；[入站登录与系统默认文件恢复](../../documents/darwin-ssh.md)
- `system.nix`: 系统设置与主用户目录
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

Artemis 通过 Homebrew 的官方 `chen08209/tap/flclash` 安装到
`/Applications/FlClash.app`，当前使用本地配置
`J1900 融合（含自建）`，保留 J1900 的三个 provider、自建节点、代理组、DNS 和分流规则。provider 每小时从原地址更新。

FlClash 0.9.4 把配置列表保存在
`~/Library/Application Support/com.follow.clash/database.sqlite`，配置文件和缓存位于
`profiles/`。应用重装不等于配置恢复；完整迁移文件及回退方式见[网络与代理策略](../../documents/network-proxy.md#融合配置保存与恢复)。

`secrets/flclash.nix` 解密的 `/run/agenix/flclash-subscriptions` 只保存旧的 `新增订阅`、`SELOM`
两条地址，不包含融合结构和自建配置，不能代替完整配置导入。旧的两个独立 profile 保留作回退。

系统代理和 TUN 在应用内按需开启；第一次开启 TUN 时，FlClash 会请求管理员授权。

[FlClash 官方发布](https://github.com/chen08209/FlClash/releases/tag/v0.9.4)

更完整的 nix-darwin 说明见官方 [nix-darwin](https://github.com/nix-darwin/nix-darwin) 仓库和
[选项手册](https://nix-darwin.github.io/nix-darwin/manual/)。
