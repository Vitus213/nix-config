# 全新 NixOS 机器部署本仓库并启用 preservation

这份文档记录的是当前仓库的实际部署流程，目标是在一台全新的 NixOS 机器上套用本仓库里的 desktop 配置，并且启用
`preservation`。它不是通用 NixOS 教程。

当前关键约束:

- 默认用户名来自 `vars/default.nix`，当前是 `vitus`
- desktop 主机配置参考 `hosts/olympians-apollo/`
- preservation 共享配置在 `hosts/_shared/preservation.nix`，由启用它的主机 `default.nix` 导入
- agenix 的 NixOS 配置在 `secrets/nixos.nix`
- preservation 开启时，agenix 解密 identity 直接使用
  `/persistent/home/vitus/.ssh/id_ed25519`，与挂载后的用户 key 相同
- `/home/vitus/.ssh` 已经在 preservation 用户目录列表里，重启后应该保留

当前版本依据:

- 当前配置的 `system.stateVersion` 是 `25.11`
- 当前 `flake.lock` 锁定 `preservation` 为 `nix-community/preservation` 的
  `717cdb87ac3df05ca6865e1b31ee902e2e2d7952`
- 当前 `flake.lock` 锁定 `agenix` 为 `ryantm/agenix` 的 `4835b1dc898959d8547a871ef484930675cb47f1`
- 分区、格式化、`nixos-generate-config --root /mnt` 和 `nixos-install` 顺序参考 NixOS 官方安装手册
- agenix identity 配置参考 agenix README；preservation 行为参考 preservation README 和本仓库
  `hosts/_shared/preservation.nix`

## 0. 最快成功路径

如果目标只是让一台全新 NixOS 机器尽快能 rebuild 这套 NixCoffee，按这个顺序做:

1. ISO 里先准备 `/mnt`、`/mnt/boot`、`/mnt/persistent`，确认 `/persistent` 未来有真实挂载或目录。
2. 生成当前机器的 `hardware-configuration.nix`，不要直接复用旧机器的硬件配置。
3. 如果新机器还不能访问 private `mysecrets`，首次安装先临时关闭 `modules.secrets.desktop.enable`。
4. 先完成一次能启动的 `nixos-install`，不要在 secrets 和 `/persistent` 没准备好前反复 `just local`。
5. 第一次重启前，把 `/etc/machine-id` 和 SSH host keys 移到 `/mnt/persistent`。
6. 第一次启动后，生成 `/home/vitus/.ssh/id_ed25519`，把 public key 加入 private secrets
   recipients，并在能解旧 secrets 的机器上 rekey。
7. 把仓库放到 `/home/vitus/nix-config` 的真实持久化目标里；如果该路径已经被 preservation
   bind 成空目录，按本文第 10 节修复。
8. 执行 `nix flake update mysecrets`，确认
   `nix eval .#nixosConfigurations.$(hostname).config.age.identityPaths --json` 输出用户 key。
9. 最后再运行 `just local debug` 或 `sudo nixos-rebuild switch --flake .#$(hostname)`。

这条路径的核心是: 先有 `/persistent`，再有用户 agenix identity，再 rekey private
secrets，最后才正式切换系统。

## 1. 先理解部署顺序

全新机器最容易踩坑的地方不是 Nix 语法，而是启动顺序:

1. 先用 ISO 分区、格式化、挂载目标系统
2. 生成本机 `hardware-configuration.nix`
3. 先让系统能安装并启动
4. 第一次启动后生成 `/home/vitus/.ssh/id_ed25519`
5. 用这把 key 的 public key 去 private secrets 仓库 rekey
6. 更新本仓库的 `mysecrets` input
7. 再执行正式 `nixos-rebuild switch`

不要跳过第 4 到第 6 步。否则 agenix 会解不开 secrets，后续会出现一串看起来像 `/etc/agenix` 或
`/run/agenix.d` 的错误，但根因其实是 age 解密失败。

## 2. 在 ISO 里准备环境

本仓库也提供 `nix build .#apollo`、`nix build .#generic` 两份桌面 ISO，使用 NixOS 原生
`system.build.images.iso`，显式启用 EFI 与 USB 混合引导。构建结果不等于已通过实机启动；首次部署优先使用官方安装 ISO，主机专用镜像还包含该主机配置和对应访问前提。

从官方 NixOS ISO 启动后，先进一个带常用工具的 shell:

```bash
nix-shell -p git vim just nushell
```

确认目标磁盘。下面示例假设磁盘是 `/dev/nvme0n1`，实际机器必须按 `lsblk` 结果替换。

```bash
lsblk
```

## 3. 分区、格式化、挂载

当前仓库的 preservation 方案需要一个持久化挂载点 `/persistent`。最简单的布局是:

- `/boot`: EFI system partition，vfat
- `/`: root 文件系统
- `/persistent`: 持久化数据目录

如果使用一个普通 ext4 root 分区，可以在安装前先创建 `/mnt/persistent`
目录。这个目录会跟随 root 文件系统保留，不是单独分区；优点是最快，缺点是以后想清空 root 时要格外小心。

如果使用 btrfs，建议单独建 `@persistent` subvolume 并挂载到
`/mnt/persistent`。如果使用单独分区或 LUKS，也必须保证最终系统里有一个路径挂载到 `/persistent`，对应
`fileSystems` 设置 `neededForBoot = true`；agenix 在 initrd
activation 中直接读取持久化 identity，不能等用户 `.ssh` 的后续 bind mount。见
[Secrets 启动解密](../secrets/README.md#启动解密与用户目录挂载)。

示例，创建 ESP 和 root 分区:

```bash
parted /dev/nvme0n1 -- mklabel gpt
parted /dev/nvme0n1 -- mkpart ESP fat32 2MB 629MB
parted /dev/nvme0n1 -- set 1 esp on
parted /dev/nvme0n1 -- mkpart primary 630MB 100%
```

示例，使用 ext4:

```bash
mkfs.fat -F 32 -n ESP /dev/nvme0n1p1
mkfs.ext4 -L nixos /dev/nvme0n1p2

mount /dev/disk/by-label/nixos /mnt
mkdir -p /mnt/boot /mnt/persistent
mount /dev/disk/by-label/ESP /mnt/boot
```

如果你要用 LUKS 或 btrfs subvolume，可以参考
[LUKS + Btrfs 分区示例](./luks-btrfs-layout.md)，但要保留一个最终挂载到 `/persistent` 的持久化位置。

挂载完成后立刻检查:

```bash
findmnt /mnt
findmnt /mnt/boot
test -d /mnt/persistent
```

如果 `/mnt/persistent` 不存在，后续不要继续安装 preservation 主机配置。

## 4. 生成并迁移硬件配置

生成当前机器的硬件配置:

```bash
nixos-generate-config --root /mnt
```

把仓库 clone 到临时目录，再把生成的硬件配置拷贝进仓库对应主机目录。不要直接 clone 到
`/mnt/etc/nixos`，因为 `nixos-generate-config` 已经在那个目录里放了临时配置。

```bash
git clone https://github.com/Vitus213/nix-config.git /tmp/nix-config
cp /mnt/etc/nixos/hardware-configuration.nix \
  /tmp/nix-config/hosts/olympians-apollo/hardware-configuration.nix
```

然后检查这些项是否符合当前机器:

- `boot.initrd.availableKernelModules`
- `boot.kernelModules`
- `fileSystems."/"`.
- `fileSystems."/boot"`.
- `swapDevices`
- CPU 微码，例如 `hardware.cpu.amd.updateMicrocode`
- 是否需要 NVIDIA 配置

如果是新增主机，不要直接覆盖 `apollo`。应该复制一个类似主机目录，改:

- `hosts/<new-host>/default.nix`
- `hosts/<new-host>/hardware-configuration.nix`
- 如需持久化，导入共享的 `hosts/_shared/preservation.nix`
- `outputs/x86_64-linux/default.nix` 的 `hosts.<new-host>`，键名决定 hostname
- `vars/networking.nix`，如果需要固定网络信息

如果这台新机器还没有任何能访问 private `mysecrets` 的 SSH key，第一次安装可以先临时关掉 desktop
secrets。以 Apollo 为例，在 `hosts/olympians-apollo/default.nix` 的主机配置中临时增加以下设置，保留
`hosts.apollo.personal = true` 以便使用 preservation 选项。

```nix
modules.secrets.desktop.enable = false;
```

这会同时停用 FlClash 订阅和 Apollo 的 sudo 密文。完成 `~/.ssh/id_ed25519` 生成、私库授权和
`nix flake update mysecrets` 后删除这行临时设置，恢复平台默认值。

## 5. 确认 preservation 配置

主机配置需要导入 preservation（当前 apollo 使用共享文件）:

```nix
imports = [
  ../_shared/preservation.nix
];
```

并且 `preservation.nix` 里需要启用:

```nix
preservation.enable = true;
modules.secrets.preservation.enable = true;
```

当前 NixOS 已移除 scripted initrd，默认只有 systemd initrd；不再设置旧
`boot.initrd.systemd.enable`。

`modules.secrets.preservation.enable = true` 很关键。它会让 `secrets/nixos.nix` 里的 agenix 使用:

```nix
"/persistent/home/${myvars.username}/.ssh/id_ed25519"
```

而不是 `/etc/ssh/ssh_host_ed25519_key`。直接读取持久化源，避免启动解密时用户 `.ssh` 尚未挂载。

不要在 Nix 配置里写 `~/.ssh/id_ed25519`。`~` 是 shell 展开规则，Nix 模块里不会自动展开。

当前 preservation 已经持久化了这些关键数据:

- `/etc/machine-id`
- `/etc/ssh/ssh_host_ed25519_key`
- `/etc/ssh/ssh_host_rsa_key`
- `/var/lib/nixos`
- `/var/lib/systemd`
- `/home/vitus/.ssh`
- `/home/vitus/nix-config`
- Home Manager 和 Nix profile 相关目录

注意: preservation 只负责把这些路径映射到
`/persistent`。它不会自动把 root 文件系统里已有的内容复制过去。如果 `/home/vitus/nix-config`
已经存在，但 `/persistent/home/vitus/nix-config` 是空的，正式切换后看到的会是空目录。

Apollo 当前使用普通 ext4 根分区，`/persistent`
是其中的目录；当前没有清空根目录或回滚快照的启动逻辑。保留 preservation 是为了继续维护已声明的路径映射，并不表示 root 是临时文件系统。

`/etc/agenix/*` 只保留指向 `/run/agenix/*`
的链接，不再持久化解密后的文件。升级旧配置时，activation 在 agenix 完成后、`/etc` 激活前，确认
`/etc/agenix` 与 `/persistent/etc/agenix` 是同一个目录后卸载旧 bind
mount；未知来源或卸载失败会终止激活。旧 `/persistent/etc/agenix` 内容保留，不自动删除；详见
[Secrets 管理](../secrets/README.md)。

## 6. 安装系统

在 ISO 里执行安装。以 `apollo` 为例:

```bash
cd /tmp/nix-config
nixos-install --root /mnt --flake .#apollo --no-root-password --show-trace --verbose
```

如果安装阶段因为 private `mysecrets` 拉取失败，可以先用能访问 GitHub private repo 的 SSH
key，或者临时把 desktop secrets 关掉完成 bootstrap。不要把 private key 复制进 `/nix/store`
或提交进仓库。

如果你临时关掉了 desktop secrets，这次安装不会生成 `/etc/agenix/*`，这是预期行为。

安装完成后不要马上重启。先把首启必需的状态放进 `/persistent`。

## 7. 第一次重启前必须处理的持久化数据

preservation 只会按规则把路径挂到
`/persistent`，不会自动帮你把已有文件搬过去。第一次安装后要手工准备:

```bash
mkdir -p /mnt/persistent/etc/ssh

if [ -f /mnt/etc/machine-id ]; then
  mkdir -p /mnt/persistent/etc
  mv /mnt/etc/machine-id /mnt/persistent/etc/
fi

if ls /mnt/etc/ssh/ssh_host_* >/dev/null 2>&1; then
  mv /mnt/etc/ssh/ssh_host_* /mnt/persistent/etc/ssh/
fi
```

如果你已经在 chroot 或 `nixos-enter` 里操作，路径可能是 `/etc/...` 和 `/persistent/...`，不要混用。

然后同步并重启:

```bash
sync
umount -R /mnt
reboot
```

## 8. 第一次启动后生成用户 agenix identity

登录新系统后，先确认当前用户是 `vitus`，并生成 agenix 要用的 key:

```bash
mkdir -p ~/.ssh
chmod 700 ~/.ssh
ssh-keygen -t ed25519 -a 256 -C "vitus@$(hostname)-agenix" -f ~/.ssh/id_ed25519
chmod 600 ~/.ssh/id_ed25519
chmod 644 ~/.ssh/id_ed25519.pub
```

这把 key 现在有两个用途:

- 作为 agenix 的 NixOS 解密 identity
- 作为访问 private `mysecrets` input 的 SSH identity，前提是你把它加到 GitHub

确认 preservation 会保留它:

```bash
ls -la ~/.ssh/id_ed25519 ~/.ssh/id_ed25519.pub
```

## 9. Rekey private secrets

在能解密现有 secrets 的机器上，进入 private secrets 仓库，把新机器的 public key 加入
`recipients.nix`。

```bash
cat ~/.ssh/id_ed25519.pub
```

只在真实交互式终端中 rekey，避免空标准输入覆盖明文。

```bash
cd /path/to/my-secrets
just check
just rekey ~/.ssh/id_ed25519
git add recipients.nix -- *.age
git commit -m "rekey secrets for <host>"
git push
```

如果旧机器仍然使用 host key 解密，则用旧机器自己的 identity:

```bash
sudo agenix -r -i /etc/ssh/ssh_host_ed25519_key
```

重点是: rekey 命令的 `-i` 参数必须是当前机器能解开旧 secrets 的私钥；新机器的
`~/.ssh/id_ed25519.pub` 必须已经在 recipients 里。

## 10. 更新本仓库的 secrets input 并正式切换

回到新机器后，把仓库放到用户目录。`/home/vitus/nix-config` 已经被 preservation 管理:

```bash
git clone https://github.com/Vitus213/nix-config.git ~/nix-config
cd ~/nix-config
```

如果 `~/nix-config` 已经存在但里面没有 `.git`，通常是 preservation 已经把它 bind 到空的
`/persistent/home/vitus/nix-config`。先确认:

```bash
findmnt ~/nix-config
ls -la ~/nix-config
ls -la /persistent/home/vitus/nix-config
```

如果确认是空目录，可以直接把仓库 clone 到这个持久化目标:

```bash
rm -rf ~/nix-config
git clone https://github.com/Vitus213/nix-config.git ~/nix-config
```

如果 `rm -rf ~/nix-config` 提示目标是挂载点，先不要强删，改为把内容 clone 到临时目录再复制进去:

```bash
git clone https://github.com/Vitus213/nix-config.git /tmp/nix-config
cp -a /tmp/nix-config/. ~/nix-config/
```

如果你在 ISO 阶段修改过硬件配置但还没提交，需要把那些改动带回来。最稳妥的做法是在 ISO 阶段就提交到你自己的 repo，或者第一次启动后重新执行:

```bash
sudo nixos-generate-config
cp /etc/nixos/hardware-configuration.nix \
  ~/nix-config/hosts/olympians-$(hostname)/hardware-configuration.nix
```

然后更新 secrets input:

```bash
nix flake update mysecrets
```

如果 ISO 阶段临时关闭了 desktop secrets，删除主机模块中临时加入的
`modules.secrets.desktop.enable = false`。

先求值确认 agenix identity:

```bash
nix eval .#nixosConfigurations.$(hostname).config.age.identityPaths --json
```

对 `apollo`，期望输出类似:

```json
["/persistent/home/vitus/.ssh/id_ed25519"]
```

正式切换:

```bash
sudo nixos-rebuild switch --flake .#$(hostname) --show-trace --verbose
```

或者用仓库的 Justfile:

```bash
nix shell nixpkgs#just nixpkgs#bash
just plan
just local debug
```

`just local` 优先使用 `NIXCFG_HOSTNAME`，否则按 `hostname` 匹配。也可用
`just local-host <主机> build` 先构建指定配置。

如果以后启用 MySQL、MariaDB、PostgreSQL 或其他服务密钥，也按同一原则处理: 不要把明文写进本仓库；先把新机器的 public
key 加入 private secrets recipients，rekey 并更新 `mysecrets` input，再启用依赖这些 secret 的模块。

## 11. 常见错误和处理

### agenix 报 `/run/agenix.d/...tmp` 不存在

典型日志:

```text
chmod: cannot access '/run/agenix.d/4/totp-secrets.conf.tmp': No such file or directory
mv: cannot stat '/run/agenix.d/4/totp-secrets.conf.tmp': No such file or directory
Activation script snippet 'agenixInstall' failed
```

这通常不是 chmod 或 mv 的问题，而是更早的 `age` 解密失败。检查:

```bash
nix eval .#nixosConfigurations.$(hostname).config.age.identityPaths --json
ls -la ~/.ssh/id_ed25519
```

然后确认 `~/.ssh/id_ed25519.pub` 已经加入 private
secrets 仓库 recipients，并且已经 rekey、push、更新 `mysecrets` input。

### `/etc/agenix/*` 创建失败

典型日志:

```text
could not create target /etc/agenix/nix-access-tokens
could not create target /etc/agenix/totp-secrets.conf
```

如果前面同时有 agenix 解密失败，先修 rekey。`/etc/agenix/*` 现在通过 `/etc/static/agenix/*` 链接到
`/run/agenix/*`，再由 agenix 指向
`/run/agenix.d/<generation>/*`；文件权限由 age 声明控制。若日志出现
`Refusing to unmount unknown /etc/agenix source` 或 `umount`
失败，应检查挂载来源和占用，不要通过重新复制 secret 到 `/persistent` 绕过迁移。

### 忘了把文件搬到 `/persistent`

症状:

- 重启后 `/etc/machine-id` 变化或丢失
- SSH host key 变化
- NetworkManager 配置消失
- 用户 `.ssh/id_ed25519` 不见了

处理方式:

1. 检查对应路径是否在 `preservation.nix` 的 `directories` 或 `files` 中
2. 把当前有效文件搬到 `/persistent` 对应位置
3. 重新 `nixos-rebuild switch`

### 运行中的系统新增 preservation 条目会遮蔽已有数据

症状:

- `nixos-rebuild switch` 之后某个用户目录突然“空了”，使用它的服务报 I/O 错误或 503
- `findmnt <路径>` 显示它已被 bind 到 `/persistent` 下的同名目录

原因:条目首次生效时，switch 会启动对应的 `.mount` 单元，把 `/persistent`
下的（空）目录挂到现有路径上；原目录里的数据没有被删除，只是被挂载点盖住了。

处理方式（需要 sudo）:

1. 先停掉正在使用该目录的服务，避免新数据写进空目录
2. `sudo mkdir -p /mnt/rootfs && sudo mount --bind / /mnt/rootfs`，从 `/mnt/rootfs/<原路径>`
   取回数据
3. 把数据复制到 `/persistent/<原路径>`，再 `sudo umount /mnt/rootfs`
4. 启动服务；以后在运行中的机器上新增 preservation 条目前，先把数据搬进 `/persistent`

2026-12-01 的实例:apollo 把 `.local/share/activitywatch`
加入 preservation 后首次 switch，aw-server-rust 的 SQLite 被盖住，提交报
`disk I/O error`、数据锁中毒后所有请求 503，采集器随之反复重启。见
[ActivityWatch 与 tailctl 时间记录](./activitywatch-tailctl.md#验证)。

### `~/nix-config` 变成空目录

症状:

- `cd ~/nix-config` 成功，但 `git status` 报不是 git 仓库
- `ls ~/nix-config` 基本为空
- `findmnt ~/nix-config` 显示它来自 `/persistent/home/vitus/nix-config`

处理方式:

1. 确认 `/persistent/home/vitus/nix-config` 是目标持久化目录
2. 把仓库重新 clone 或复制到 `~/nix-config`
3. 确认 `~/nix-config/.git` 存在后再运行 `just local`

不要在空的 `~/nix-config` 里直接运行 rebuild。那会让排障路径变得很乱。

### private `mysecrets` 拉取失败

如果 `nixos-install` 或 `nixos-rebuild` 在取 `mysecrets` input 时失败，先确认新机器是否能访问
`https://github.com/Vitus213/my-secrets.git`，以及当前 SSH/GitHub 凭据是否有权限。

bootstrap 阶段可以临时关闭
`modules.secrets.desktop.enable`，先得到一个能启动的系统。完成用户 key 生成、GitHub 授权、private
secrets rekey 和 `nix flake update mysecrets` 后，再恢复 desktop secrets。

### 不要在第一次部署时运行高影响切换

这些命令会构建并切换当前系统:

```bash
just local
just local debug
sudo nixos-rebuild switch --flake .#apollo
```

在确认硬件配置、secrets rekey、`age.identityPaths` 都正确前，不要反复执行。先用:

```bash
nix eval .#nixosConfigurations.apollo.config.age.identityPaths --json
just test linux
```

## 12. 最小检查清单

正式切换前确认:

- `hostname` 和 flake output 名一致，例如 `apollo`
- `hosts/olympians-<host>/hardware-configuration.nix` 来自当前机器
- 主机 `default.nix` 已导入 `hosts/_shared/preservation.nix`
- `/persistent` 已经存在并挂载
- `~/nix-config/.git` 存在，仓库没有被空的 preservation 目录覆盖
- `/home/vitus/.ssh/id_ed25519` 存在
- `~/.ssh/id_ed25519.pub` 已加入 private secrets recipients
- private secrets 已 rekey 并 push
- `nix flake update mysecrets` 已执行
- `nix eval .#nixosConfigurations.<host>.config.age.identityPaths --json` 输出用户 key

这些都满足后，再执行 `nixos-rebuild switch`。
