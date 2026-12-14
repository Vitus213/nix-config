# Homelab SSH Key `ssh-key-romantic`

本文记录当前 homelab SSH 专用密钥的管理方式。它只描述当前仓库实际配置，不记录任何私钥内容。

## 当前设计

`ssh-key-romantic` 是连接内网 `192.168.*` 主机使用的专用 SSH 私钥。Home Manager 的 SSH 配置入口是
`home/base/tui/ssh.nix`，当前使用 `programs.ssh.settings` 和 OpenSSH 原生命令名生成
`~/.ssh/config`。对 `192.168.*` 会生成：

```sshconfig
Host 192.168.* *-lan
  ForwardAgent yes
  IdentitiesOnly yes
  IdentityFile /etc/agenix/ssh-key-romantic
  IdentityFile ~/.ssh/id_ed25519
```

三台日常机器的别名普通用户均为 `vitus`。`<host>` 走 Tailnet 固定地址，出门后同样可达； `<host>-lan`
保留局域网地址：

| 别名          | 地址             | 用户目录       |
| ------------- | ---------------- | -------------- |
| `apollo`      | `100.64.0.17`    | `/home/vitus`  |
| `apollo-lan`  | `192.168.100.4`  | `/home/vitus`  |
| `athena`      | `100.64.0.18`    | `/home/vitus`  |
| `athena-lan`  | `192.168.100.11` | `/home/vitus`  |
| `artemis`     | `100.64.0.20`    | `/Users/vitus` |
| `artemis-lan` | `192.168.100.5`  | `/Users/vitus` |

地址表在 `vars/networking.nix` 的 `hostsAddr`，背景见
[Tailnet 与跨网访问](./tailnet.md)。客户端入口为 `home/base/tui/ssh.nix`，系统级
`/etc/ssh/ssh_config` 和 `ssh_known_hosts` 由同一张表生成。 `192.168.*` 地址与 `<host>-lan`
别名连接会先尝试 homelab key，再尝试本机 `~/.ssh/id_ed25519`；三台不带 `-lan`
的别名使用各自的默认设备密钥。

`vars/default.nix` 的 `lanSshAuthorizedKeys` 记录三台实际公钥，`modules/base/users.nix`
仅将它们追加到这三台的 `vitus`
授权，不扩展到其他机器或 root。Apollo 与 Artemis 复用现有设备密钥；Athena 的 Ed25519 设备密钥在本机新建，私钥
`0600`、`.ssh` 目录 `0700`，用于无人值守的用户间 SSH。私钥不复制、不进入 Git 或 Nix
store；Athena 的 agenix identity 仍是其 `/etc/ssh/ssh_host_ed25519_key`，不与新设备密钥混用。

2026-11-24 起，Artemis 当前默认钥匙（注释 `zhzvitus@gmail.com`）移入
`mainSshAuthorizedKeys`，随主清单授权到各主机的 `vitus` 与 `root`；`lanSshAuthorizedKeys`
只保留 apollo 与 `vitus@athena-lan`。三台之间的普通用户互信不变。

2026-10-29 已分别验证 Apollo → Athena、Apollo → Artemis、Athena → Apollo、Athena → Artemis、Artemis
→ Apollo、Artemis → Athena。六次均使用 `BatchMode=yes`、
`ControlPath=none`、`IdentityAgent=none`、`ForwardAgent=no`，执行 `hostname`
并返回目标主机名；没有借用主控连接或转发的 agent 冒充源机器认证成功。原有授权公钥均保留。

三台均可直接运行
`ssh apollo`、`ssh athena`、`ssh artemis`；在家或在家庭局域网之外都可用。局域网内或 Tailscale 不可用时用
`ssh <host>-lan`。Tailnet 地址、DHCP 地址或主机密钥改变时，在 `vars/networking.nix`
同步更新。回滚时仅撤销三机 LAN 附加授权、对应别名和固定指纹，不删除原设备密钥及无关授权。

2026-11-08 新增 J1900（`ssh j1900`，`192.168.100.3`，Debian 13，普通管理用户
`vitus`）。其独立出站公钥 `vitus@j1900-lan` 的指纹为
`SHA256:IhtbO1xsZMbPYxI6eFf25Y1fzgn2ZcuQ8dLz/nMXgew`，声明在 `vars/default.nix` 的
`j1900SshAuthorizedKey`，仅授权 Apollo /
Artemis 普通用户，不授权 root 或 Athena。Apollo 已部署并通过 J1900 独立设备密钥验证；Artemis 离线，待部署和验收。J1900 私钥不离开本机；其
`vitus` 使用密码 sudo，不加入 docker 组。

2026-12-07 为 artemis 当前设备 key 增加了 J1900 的 root 管理授权，公钥指纹为
`SHA256:iwHRlN2yHHWCbRoUTybd9Pikg13qDJLqvTNwWxb28r0`。J1900 的 `/root/.ssh/authorized_keys`
中该条注释为
`artemis-root-management`，不带强制命令；私钥仍只在 artemis。Athena 原有 key 的 root 授权继续限制为来自
`192.168.100.11` 的 Vaultwarden 只读 `rrsync`，普通用户授权不变。撤销新增权限时，只移除
`artemis-root-management` 对应的一条公钥。

2026-11-15 新增 `ssh lab`：共享入口 `home/base/tui/ssh.nix` 指向
`dragonos@100.64.0.4:2222`（headscale.samuka007.top 的 dragonos-lab）。使用各主机
`~/.ssh/id_ed25519`、IdentitiesOnly，不转发 agent；通过 `HostKeyAlias dragonos-lab-openssh` 和
`~/.ssh/known_hosts_lab` 固定已核实的 ED25519
key，严格验证开启。Apollo、Athena、Artemis 当前配置已同步，并逐台用本机私钥验证 `ssh lab`
返回 nixos/dragonos，Incus 6.0.6 可用。目标用户授权位于
`/home/dragonos/.ssh/authorized_keys`，三把现用公钥已加入；普通 sshd 禁止 root，Tailscale
SSH 入口与 2222 的普通公钥入口不同。三台部署时不执行 rebuild。以后替换目标主机应先核对指纹再更新 trust 文件；撤销别名时同时移除共享声明及当前配置。

这把 key 和 `/home/vitus/.ssh/id_ed25519` 不是同一个角色:

- `/persistent/home/vitus/.ssh/id_ed25519`: preservation NixOS 的 agenix identity；与挂载后的
  `~/.ssh/id_ed25519` 相同，直接读持久化路径以供 initrd activation 解密。
- `/etc/agenix/ssh-key-romantic`: homelab SSH 登录私钥，用来登录内网机器。

当前 `ssh-key-romantic` 的 public key 是:

```text
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMpmGeM4GP8Kv8lMTac4YYvBFmTO5qPoaHZgFz+FOkoG ssh-key-romantic homelab 2026-06-29
```

指纹:

```text
SHA256:Hxrb0W0iIlN8gHKowcouWUF13946VX9/hSj/M6biqm8
```

## 三机统一部署验收（2026-10-29）

三台系统基于 nix-config `28270764` 构建并完成切换，my-secrets 均为
`0ad61861317f47035109015b1cfc4f72088893b8`，`flake.lock`
使用同一密钥版本，其他 input 未变。后续仅追加文档验收记录的提交同样在三台拉齐，不要求为纯文档变更再次切换系统。

| 主机    | 已激活系统                                                                               |
| ------- | ---------------------------------------------------------------------------------------- |
| Apollo  | `/nix/store/sqd04cvp04jk5xzj0fghdzqs36mnd6pg-nixos-system-apollo-26.11.20261014.55bfb4d` |
| Athena  | `/nix/store/2ldzj2qlqsib6bijsbkwlnvxx49ndyd8-nixos-system-athena-26.11.20261014.55bfb4d` |
| Artemis | `/nix/store/rlyi3442mvfnxshzf4w4pg1v0gmp0mbd-darwin-system-26.11.4cff07d`                |

三台原生构建和最终 switch 均返回 0；`just test`、相关 `pre-commit`
检查和 OMP 生成器回归通过。切换后再次使用独立设备密钥完成六方向 SSH，三台普通新 OMP 的 `/model`
中 Magpie 模型 ID 均与网关逐项相同（当时为 25 项）。临时禁用 OMP retry /
modelFallback 后，三台实际调用 Auto 路由分别返回
`LAN_APOLLO_OK`、`LAN_ATHENA_OK`、`LAN_ARTEMIS_OK`。

Athena 首次激活遇到手工创建的 Magpie 自启链接冲突；以 `systemctl --user disable magpie`
撤去旧链接（不停止进程），由 Home Manager 接管后重新 switch 成功，unit 最终为 `enabled` /
`active`，`home-manager-vitus.service` 为 active。配置目录与上游、登录状态未删除。

Apollo 原未提交的网关迁移增量已保存为独立提交并合入统一版本，另保留
`preserve-apollo-wip-before-lan-sync-20261029` stash。原密钥密文增量备份保留在 Apollo 的
`~/.local/state/my-secrets-sync/20261028T180922Z/`，权限 `0700`。恢复钥匙的处理边界见
[Secrets 管理](../secrets/README.md#private-secrets-仓库)。

## 文件位置

私有 secrets 仓库:

```text
/home/vitus/my-secrets/ssh-key-romantic.age
```

`my-secrets/catalog.nix` 的 `nixos` 组登记 `ssh-key-romantic.age`。`secrets.nix` 读取
`recipients.nix`，生成该文件的 `publicKeys` 规则。

NixOS secrets 配置:

```text
secrets/nixos.nix
```

系统激活后解密出口:

```text
/etc/agenix/ssh-key-romantic
```

目标文件权限（`/etc/agenix/ssh-key-romantic` 是指向 agenix 运行时文件的链接）:

```text
0400 vitus
```

## 更新流程

在能解密现有 secrets 的机器上执行。当前 `apollo` 使用 preservation，因此 agenix identity 是:

```text
/persistent/home/vitus/.ssh/id_ed25519
```

生成或更新 `ssh-key-romantic.age` 时，不要在非交互 stdin 下执行 `agenix -r`。当前 `agenix 0.15.0`
在非交互 stdin 下会把 `EDITOR` 设为 `cp -- /dev/stdin`，空 stdin 会把 secret 明文写成 0 字节。

安全做法是在临时目录生成 SSH 私钥后，直接使用 `age` 按 `secrets.nix` recipients 加密:

```bash
cd /home/vitus/my-secrets
nix-instantiate --json --eval --strict -E \
  '(let rules = import ./secrets.nix; in rules."ssh-key-romantic.age".publicKeys)' |
  jq -r '.[]'
```

然后提交并推送 `my-secrets`，回到 `nix-config` 更新 `mysecrets` flake input:

```bash
cd /home/vitus/nix-config
nix flake update mysecrets
```

最后切换系统配置后，确认:

```bash
stat -Lc '%U %G %a %n' /etc/agenix/ssh-key-romantic
ssh -G 192.168.100.1 | rg 'identityfile|identitiesonly|forwardagent'
```

## SSH Config 权限处理

OpenSSH 的 per-user config 是
`~/.ssh/config`。该文件权限必须严格，至少不能被其他用户写入。当前环境里 Home Manager 生成的
`~/.ssh/config` symlink 指向 Nix store，而 Nix store owner 显示为 `nobody:nogroup`，OpenSSH 会报:

```text
Bad owner or permissions on /home/vitus/.ssh/config
```

因此当前 Home Manager 配置在激活后把生成的 symlink 转成用户拥有的普通文件:

```text
/home/vitus/.ssh/config
```

目标权限:

```text
0600 vitus
```

该 materialize 逻辑只处理生成文件的所有权和权限，不改变 `programs.ssh.settings`
中定义的 Host 规则。不要改回已废弃的 `programs.ssh.matchBlocks`，否则 Home
Manager 会在求值时再次提示迁移 warning。

## 路由器授权

`ssh-key-romantic` 只解决本机 SSH 私钥可用问题。要让它登录软路由，仍需要把 public
key 加到路由器的 root 授权列表。

这属于凭据和路由器访问控制变更，执行前必须单独确认。不要在未确认前修改路由器
`authorized_keys`、Dropbear 或 OpenSSH 配置。

## 验证

已执行:

```bash
nixfmt --check secrets/nixos.nix home/base/tui/ssh.nix
nix eval --json .#nixosConfigurations.$(hostname).config.age.secrets.ssh-key-romantic.file
nix eval --json .#nixosConfigurations.$(hostname).config.environment.etc."agenix/ssh-key-romantic".mode
```

`my-secrets` 已有密文 rekey 后，使用解密内容哈希确认以下 secret 明文未变化:

- `alias-for-work.nushell.age`
- `github_token.age`
- `nix-access-tokens.age`
- `totp-secrets.conf.age`

更正记录:

- 初次写入 `ssh-key-romantic.age` 时错误使用了非交互 stdin 路径，导致密文解密后是 0 字节。
- 2026-06-29 已重新生成全新的 Ed25519 SSH key，并直接通过 `age` 按 `secrets.nix` recipients 加密。
- 修正后解密出的私钥大小为 432 字节，能推导出上方 public key 和指纹。
- 新 public key 需要重新加入目标 homelab 主机的 `authorized_keys` 后才能用于 SSH 登录。
- 一次软路由 SSH 测试虽然成功，但 OpenSSH debug 显示认证方式是 `none`，不能作为 `ssh-key-romantic`
  已被路由器接受的证据。

## 回滚

如果要回滚本设计:

1. 在 `secrets/nixos.nix` 中移除 `ssh-key-romantic` 的 `age.secrets` 声明。
2. 移除 `environment.etc."agenix/ssh-key-romantic"` 映射。
3. 在 `home/base/tui/ssh.nix` 中删除或替换 `192.168.*` 的 `IdentityFile`。
4. 重新切换系统配置。

不要直接删除 `my-secrets/ssh-key-romantic.age`，除非确认所有主机不再引用它。

## 来源

- agenix README: https://github.com/ryantm/agenix
- ssh_config(5): https://man7.org/linux/man-pages/man5/ssh_config.5.html
