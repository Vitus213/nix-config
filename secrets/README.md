# Secrets 管理

这个目录定义当前仓库如何通过 agenix 使用私有 secrets。真正的密文文件放在 private
secrets 仓库里，并作为 flake input 传入本仓库。

应用、网站和密码仓库相关内容见
[home/base/tui/password-store](../home/base/tui/password-store/README.md)。

## 清单与挂载

`secrets/catalog.nix`
按用途生成配置。公共七项由 Apollo、Athena、Artemis 和 Hermes 使用，NixOS 桌面另有 SSH 与 TOTP。三台物理机使用
`flclash.nix`，只有 Apollo 导入 `apollo-sudo.nix`。Generic 和 Hestia 不自动挂载个人密钥。

私库的 `catalog.nix` 按用途显式登记密文文件名，`recipients.nix` 保存共享公钥，`secrets.nix`
生成 agenix 规则。授权范围与主机自动挂载范围分开维护。`just list` 按组展示清单，`just check`
只用文件名、类型及公钥检查漏项和重复项，不解密，也无法验证密文是否能被相应私钥解开。

## 当前约定

- 普通 NixOS 主机使用 `/home/vitus/.ssh/id_ed25519` 作为 agenix identity；Darwin 主机使用
  `/Users/vitus/.ssh/id_ed25519`
- 启用 preservation 的 NixOS 主机直接使用 `/persistent/home/vitus/.ssh/id_ed25519`；它与挂载后的
  `~/.ssh/id_ed25519` 是同一把钥匙
- 独立 Home Manager 主机使用 `${config.home.homeDirectory}/.ssh/id_ed25519`
- `my-secrets/recipients.nix`
  统一平级保留 5 把核心公钥（`master_key`、`apollo`、`artemis`、`athena`、`vitus-pc`），全部 18 个密文共享
- `vars/default.nix` 的 `mainSshAuthorizedKeys` 统一平级授权 7 把公钥（上述 5 把核心公钥 + `13t` +
  `j1900`）
- NixOS 配置入口是 `secrets/nixos.nix`
- Darwin 配置入口是 `secrets/darwin.nix`
- 独立 home-manager 配置入口是 `secrets/home.nix`
- 当前主机声明的每个 secret 在 `~/.secrets/<name>` 有一条指向运行时文件的软链（见下方「`~/.secrets`
  软链」）
- 本机 private secrets 仓库路径是 `/home/vitus/my-secrets`

不要在 Nix 配置里写 `~/.ssh/id_ed25519`。`~` 是 shell 展开规则，Nix 模块里不会自动展开。

## FlClash 订阅

`secrets/flclash.nix` 为 Artemis、Athena 和 Apollo 声明
`/run/agenix/flclash-subscriptions`。密文包含 J1900 的 `新增订阅` 和 `SELOM`
两条地址。三台的现役 agenix identity 可解密，运行时文件归 `vitus`，权限为 `0400`。

## `~/.secrets` 软链

`home/base/core/secrets-links.nix` 把当前主机声明的每个 secret 映射成
`~/.secrets/<name>`，它是指向 agenix 运行时文件的软链；明文仍只在运行时文件系统里，`~/.secrets`
下不落盘明文。

| 主机                        | `~/.secrets/<name>` 指向       |
| --------------------------- | ------------------------------ |
| Apollo、Athena（NixOS）     | `/run/agenix/<name>`           |
| Artemis（Darwin）           | `/run/agenix/<name>`           |
| hermes（独立 Home Manager） | `/run/user/1000/agenix/<name>` |

- 软链在 Home Manager 激活时创建；agenix 解密完成前目标不存在，读取方要容忍文件缺失。
- `~/.secrets/<name>` 已有手工放置的文件时，首次激活先挪成
  `<name>.home-manager.backup`，确认后自行删除。
- 未声明 secret 的主机（generic、hestia）不生成软链。

## Apollo sudo 密码

`secrets/apollo-sudo.nix` 只在 apollo 声明 `apollo-sudo-password`（密文
`apollo-sudo-password.age`，单行），运行时文件归 `vitus`、权限 `0400`，经
`~/.secrets/apollo-sudo-password`
读取。用途是让代理在 apollo 自行切换系统：`scripts/activate-apollo.sh` 以 vitus 构建 toplevel，再用
`sudo -S` 从该文件读密码执行 `nix-env --set` 与 `switch-to-configuration switch`；人工部署仍用
`just local`。密文尚未部署时的首次切换用 `APOLLO_SUDO_PASSWORD_FILE` 指向临时密码文件。

风险（用户 2026-12-03 知情决定）：这把密码同时是 apollo 的登录与锁屏密码；任何以 `vitus`
运行的进程都能读到它，等同该主机上的免密 sudo；密文按现行策略授权给 `recipients.nix`
的全部 5 个核心 recipients。轮换时先改系统密码，再重新加密并推送 my-secrets。回滚：删除
`secrets/apollo-sudo.nix` 的导入与 `scripts/activate-apollo.sh`，重新
`just local`，并在 my-secrets 删除密文。

## BoxLite API key

`secrets/catalog.nix` 的公共组包含两条单行密文，运行时文件归 `vitus`，权限 `0400`，经 `~/.secrets/`
读取：

- `boxlite-api-key`：hosted API key（`api.boxlite.ai`，含 `box:exec`），对应 BoxLite CLI 的
  `BOXLITE_API_KEY`。
- `boxlite-backoffice-api-key`：生产 Backoffice 只读 key（`observability.logs.query`），目前只有软链，读取方未接入。

`BOXLITE_API_KEY` 会覆盖 CLI 已存凭据，OIDC/OAuth 登录与 `AUTH=oidc`
测试要求它为空，所以不写进 shell 启动文件，只在需要的 shell 里临时导出：

```bash
export BOXLITE_API_KEY="$(cat ~/.secrets/boxlite-api-key)"
```

## NixOS 运行时文件与旧持久化迁移

`secrets/nixos.nix` 将用户可读数据统一声明为 `owner = vitus`、`mode = "0400"`，不授予执行权限。六个
`/etc/agenix/*` 兼容入口仅指定 `source`，使用 NixOS 默认的 `mode = "symlink"`，不再复制明文到
`/etc`。消费者路径保持不变；`omp-keys` 继续直接使用 `/run/agenix/omp-keys`。

链路为 `/etc/agenix/<name>` → `/etc/static/agenix/<name>` → `/run/agenix/<name>` →
`/run/agenix.d/<generation>/<name>`。Nix store 中只记录链接目标，不包含解密后的内容。agenix 在
`/run/agenix.d` 的 ramfs 创建文件，父目录和 generation 目录权限为
`0751`，其他用户可遍历但不能列目录；文件归属 `vitus`，由文件的 `0400` 限制读取。不要用 `/etc`
链接本身的权限判断目标可读性。

旧配置将 `/etc/agenix` bind mount 到 `/persistent/etc/agenix`，该 preservation 声明已经移除。仅在
`modules.secrets.preservation.enable` 开启时，`retirePersistedAgenix` activation 会在 `agenix`
完成后运行，`etc` activation 显式依赖它。若 `/etc/agenix`
仍是挂载点，先用 inode/device 同一性确认它确实来自 `/persistent/etc/agenix`，再普通
`umount`。未知来源或卸载失败会终止激活；没有 force/lazy 卸载，也不会复制、覆盖或删除
`/persistent/etc/agenix` 中的历史明文。当次 `/etc` 激活因此能创建运行时链接，不会被旧 bind
mount 遮住。

历史副本仍可能存在于
`/persistent/etc/agenix`，本次清理不会自动擦除。它们不再作为当前 secret 的来源，日后如需归档或清理，应单独确认；本仓库没有增加删除运行数据的 activation。新生成文件的
`0400` 不会追溯收紧历史副本的权限；旧文件若曾为 `0644`，本次仍保留原状。

仅检查元数据的部署后确认方式（不读取 secret 内容）：

```bash
mountpoint /etc/agenix
readlink -f /etc/agenix/nix-access-tokens
namei -l /etc/agenix/nix-access-tokens
stat -Lc '%U %G %a %n' /etc/agenix/nix-access-tokens
sudo -u vitus test -r /etc/agenix/nix-access-tokens
```

预期 `mountpoint` 返回非挂载点，最终路径位于 `/run/agenix.d`，目标 owner 为 `vitus`、mode 为
`400`，用户可读。2026-11-15 Apollo 已 switch 并核对：挂载已移除，入口解析到
`/run/agenix.d/3`，六个目标均为 `vitus:users 0400` 且可读；历史持久化副本保留。回滚迁移应一起恢复
`/etc`
的复制声明和 preservation 映射，再按正常部署流程切换；不要只恢复旧映射，否则运行时链接会再次落到持久化目录。历史数据保留，回滚不需要删除它。

依据：[锁定 agenix 模块](https://github.com/ryantm/agenix/blob/4835b1dc898959d8547a871ef484930675cb47f1/modules/age.nix)、
[锁定 NixOS etc 模块](https://github.com/NixOS/nixpkgs/blob/d5cc6833999746cffdfe0598f7bc801a57b887a9/nixos/modules/system/etc/etc.nix)。

Darwin 的用户可读 secret 同样使用 `0400`，消费者直接读取 `/run/agenix`；旧 `/etc`
alias 过渡及 postActivation chown 已移除。Darwin 不执行上述 NixOS preservation mount 迁移。

### 启动解密与用户目录挂载

锁定的 NixOS `d5cc683` 在 initrd 中通过 chroot 执行系统 activation；preservation 的用户 `.ssh`
默认在切换根目录后才 bind mount。agenix 因此直接读取
`/persistent/home/vitus/.ssh/id_ed25519`，避免启动时读到尚未被挂载覆盖的旧 identity。若
`/persistent` 使用独立分区或 subvolume，必须将对应 `fileSystems` 声明设为
`neededForBoot = true`，保证 activation 前可访问。Apollo 当前 `/persistent` 位于 ext4 根分区中。

2026-11-16 排查确认：启动约 5.1 秒时七个 secret 均因 `no identity matched any of the recipients`
解密失败；用户 `.ssh` 到约 6.9 秒才挂载。当前正确 identity 能解密全部原密文，TOTP 密钥并未丢失。最近
`/etc/agenix` 从持久化明文改为运行时链接后，这次解密失败直接表现为 TOTP 不可用、Nushell `source`
文件缺失。不要通过删除 `source` 或恢复持久化明文来隐藏故障。

验证已覆盖最终 Apollo/Athena identity 求值、全部密文解密、真实 TOTP 展示脚本生成六位码，以及 Nushell
0.116.1 加载完整配置与解密后的 source；只输出验证结果，不输出密钥和验证码。 `just test`
与 Nix 格式检查通过，修复后的 activation 脚本已构建且 Bash 语法检查通过。本会话无免密 root，尚未恢复系统
`/run/agenix`，未切换系统或重启；开机行为仍需部署后重启验收。当前启动可在用户终端执行已构建的最小恢复入口：

```bash
sudo /nix/store/f2slczrpdkyd418jyi7frmf7v7vyjzww-apollo-restore-agenix
```

该入口由修复后的 agenix
activation 片段生成，只解密七个 secret、切换运行时链接并设置权限；不切换系统 generation。普通用户隔离冒烟已覆盖真实七个密文、链接与
`0400`，未执行 root ramfs 挂载与 chown。长期修复需要正常部署本仓库；上述 Nix
store 路径仅用于本次 Apollo 恢复，不能替代声明式部署。

依据：[NixOS initrd activation](https://github.com/NixOS/nixpkgs/blob/d5cc6833999746cffdfe0598f7bc801a57b887a9/nixos/modules/system/boot/systemd/initrd.nix#L763-L795)、
[preservation 挂载阶段](https://github.com/nix-community/preservation/blob/717cdb87ac3df05ca6865e1b31ee902e2e2d7952/module.nix)。

## Private secrets 仓库

本机 private secrets 仓库位于:

```text
/home/vitus/my-secrets
```

远端是:

```text
https://github.com/Vitus213/my-secrets.git
```

当前 `flake.nix` 通过 `mysecrets` input 引用这个仓库，并在 `flake.lock` 中锁定具体提交。修改
`/home/vitus/my-secrets` 后，可以直接在 `nix-config` 运行一键命令完成校验、提交推送与锁文件更新：

```bash
just sync-secrets                           # 默认提交信息 "chore: update secrets"
just sync-secrets "chore: update omp-keys"  # 自定义 my-secrets 提交信息
MY_SECRETS_DIR=/path/to/my-secrets just sync-secrets
```

该命令先校验 `my-secrets` 处于 `main` 且不落后远端，再运行 `just check`、按需提交并推送
`my-secrets`、执行 `nix flake update mysecrets`，并仅用 `git commit --only flake.lock`
单独提交锁文件改动（不混入其他未提交文件，也不自动 `git push` `nix-config`）。也可以手动分步执行：在
private secrets 仓库提交并推送后，回到本仓库执行 `nix flake update mysecrets`。

排查 secrets 解密失败时，优先对比三处状态:

```bash
git -C /home/vitus/my-secrets status --short
git -C /home/vitus/my-secrets log --oneline --decorate -5
jq '.nodes.mysecrets.locked' flake.lock
```

不要在本仓库文档或提交信息中写入 secret 明文、token、私钥内容或解密后的文件内容。

`master_key`
是 my-secrets 的主恢复私钥（2026-12-22 已轮换为全新无口令 `ssh-ed25519`，指纹
`SHA256:ezth01s3UuvOet+tPP5X/E3BYaZxWl4aK3xdmldSVXo`），按用户约定由这个 private 仓库正常跟踪和同步，用于兜底解密、rekey 与平级 SSH 登录；不要擅自取消跟踪或加入
`.gitignore`。工作文件权限保持 `0600`，仓库目录保持
`0700`。不得把私钥正文写进 nix-config、公开文档、聊天或日志。

当前 `agenix 0.15.0` 在非交互 stdin 下执行 `agenix -r` 时，会把 `EDITOR` 设为
`cp -- /dev/stdin`。如果 stdin 为空，它会把已解密明文覆盖为空文件后再加密。`my-secrets/justfile` 的
`just rekey` 已改用受控 tmpfs + `age -d` / `age -R` + `cmp -s`
逐字节校验并原子替换流程，严禁非交互执行 `agenix -r`。

2026-06-29 已从 private secrets 仓库的 `f1ed2a6` 恢复并重新加密这些被空明文覆盖的文件:

- `alias-for-work.nushell.age`
- `github_token.age`
- `nix-access-tokens.age`
- `totp-secrets.conf.age`

对应修复提交是 `my-secrets` 的 `73fde417974f308959b1c904f34349fe9c3e9b49`。`ssh-key-romantic.age`
创建后历史中一直解密为空，需要重新找到原始私钥内容后再生成。

## 添加或更新 secret

以下操作在 private secrets 仓库中执行。

临时进入带 agenix 的 shell:

```bash
nix shell github:ryantm/agenix#agenix
```

或者使用 ragenix:

```bash
nix shell github:yaxitech/ragenix#ragenix
```

在私库 `catalog.nix` 对应组中添加文件名，如 `xxx.age`，与命令参数完全一致，不带 `./`。新文件沿用
`recipients.nix` 中的全部接收者。创建密文后用 `just check` 核对，再单独决定需要挂载它的主机。

各主机统一获取用户 public key:

```bash
cat ~/.ssh/id_ed25519.pub
```

交互式编辑 secret（默认 identity 为 `~/.ssh/id_ed25519`）:

```bash
just edit xxx.age
```

从已有明文生成 secret:

```bash
cat xxx | agenix -e xxx.age -i ~/.ssh/id_ed25519
```

## 在本仓库使用 secret

NixOS 模块示例:

```nix
{ config, agenix, mysecrets, ... }:

{
  imports = [
    agenix.nixosModules.default
  ];

  age.identityPaths = [
    "/home/${myvars.username}/.ssh/id_ed25519"
  ];

  age.secrets."xxx" = {
    file = "${mysecrets}/xxx.age";
    mode = "0400";
    owner = "root";
    group = "root";
  };
}
```

当前仓库的 preservation 分支会改用:

```nix
"/persistent/home/${myvars.username}/.ssh/id_ed25519"
```

## 新主机 rekey 流程

1. 在新主机读取用户公钥 `~/.ssh/id_ed25519.pub`
2. 把 public key 加入 private secrets 仓库的 `recipients.nix`，运行 `just check`
3. 在一台能解开旧 secrets 的机器上执行安全 rekey（基于 tmpfs `age` + `cmp` 校验）:

```bash
just rekey                 # 默认使用 ~/.ssh/id_ed25519
just rekey ./master_key    # 或指定 master_key
```

4. 提交并推送 private secrets 仓库
5. 回到本仓库执行:

```bash
nix flake update mysecrets
```

## 常见问题

### `/run/agenix.d/*.tmp` 不存在

这通常不是 `chmod` 或 `mv` 的问题，而是更早的 age 解密失败。先检查:

```bash
nix eval .#nixosConfigurations.$(hostname).config.age.identityPaths --json
ls -la ~/.ssh/id_ed25519
```

确认当前 identity 对应的 public key 已经加入 private secrets recipients，并且已经 rekey、push、更新
`mysecrets` input。

### `/etc/agenix/*` 创建失败

如果前面同时出现 agenix 解密失败，先修 rekey。`/etc/agenix/*` 通常只是指向
`/run/agenix.d/<generation>/*` 的链接，源文件不存在时 `/etc` 阶段也会失败。

### 查看日志

NixOS:

```bash
journalctl | grep -5 agenix
```

Darwin:

```bash
tail -n 100 /Library/Logs/org.nixos.activate-agenix.stderr.log
tail -n 100 /Library/Logs/org.nixos.activate-agenix.stdout.log
```

## 相关项目

- [agenix](https://github.com/ryantm/agenix)
- [ragenix](https://github.com/yaxitech/ragenix)
