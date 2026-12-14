# 变量配置

这个目录存放跨 NixOS、nix-darwin 和 home-manager 复用的变量。

## 文件结构

```text
vars/
├── README.md
├── default.nix
├── networking.nix
└── theme.nix
```

## `default.nix`

主要内容:

- 默认用户名、全名、邮箱
- 新系统初始密码 hash
- SSH authorized keys
- 通用用户变量

这些值会被系统用户、home-manager、SSH 和远程构建配置引用。

## `networking.nix`

主要内容:

- `tailnetDomain` 与 `hostsAddr`：统一登记 `apollo`、`artemis`、`athena` 与 `j1900` 的
  `ipv4`、`publicKey`（及可选 `tailnet`、`extraHostNames`）
- `ssh.extraConfig`：由 `hostsAddr` 自动生成配置了 `tailnet` 的 `<host>`（Tailnet 固定地址）与
  `<host>-lan`（局域网地址）别名，以及 `j1900` 局域网别名
- `ssh.knownHosts`：由 `hostsAddr`
  与 GitHub 公钥自动派生，覆盖主机名、MagicDNS 名、Tailnet 地址与局域网地址

消费者包括 `modules/base/users.nix`（`programs.ssh`）、`home/base/tui/ssh.nix` 与
`hosts/olympians-apollo/home.nix`（备份目标地址）。未消费的网关、DNS、IPv6、网卡和 `hostsInterface`
生成器已经删除；主机真实网络配置仍在
`hosts/*/default.nix`，本文件不接管地址或 DNS。重新添加网关等字段前应先有明确消费者；回滚只需恢复声明，不涉及网络或应用数据删除。
[此处的公钥属于公开 SSH host key，并非 secret](../secrets/README.md)。

## `theme.nix`

主要内容:

- `theme.name`/`flavor`/`accent`：Catppuccin Mocha/Pink 身份，`themeName`
  是 GTK 与 Kvantum 共用的主题目录名
- `theme.terminalFont`：Maple Mono NF CN 字族与终端默认 13pt

消费者经 `myvars.theme`
读取：`home/base/core/theme.nix`、`kde-theme.nix`、`terminals.nix`、Neovim、Noctalia与
`modules/nixos/desktop/fonts.nix`。Niri 的 live KDL 配色与 wemeet 独立主题不从这里派生。

## 使用原则

- 新增主机时，优先在这里补充共享网络信息
- 不要在多个模块里重复写同一份地址或用户名
- 涉及密钥、密码和 token 的内容不要放在这里，应进入 private secrets 仓库并通过 agenix 使用
