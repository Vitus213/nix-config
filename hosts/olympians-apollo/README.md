# Apollo 主机

`apollo` 是当前主力 NixOS 桌面，配置入口在 `hosts/olympians-apollo/default.nix`。

相关文档:

- [全新 NixOS + preservation 部署流程](../../documents/fresh-nixos-preservation-deploy.md)

## 当前硬件

- CPU: AMD Ryzen 5 5600
- GPU: NVIDIA GeForce RTX 3070 LHR
- 网络: NetworkManager + DHCP

## 磁盘和持久化

- `/`: `/dev/disk/by-uuid/83ef9088-b0fc-49f1-bf67-51f8d8bfc2cb`，ext4
- `/boot`: `/dev/disk/by-uuid/C799-4063`，vfat
- `/home/vitus/nix-config`: 从 `/persistent/home/vitus/nix-config` bind mount
- SSH host keys 以单个文件形式持久化到 `/persistent/etc/ssh`，没有整体挂载 `/etc/ssh`
- agenix 直接读取 `/persistent/home/vitus/.ssh/id_ed25519`，避免 initrd activation 早于用户 `.ssh`
  挂载；详见 [Secrets 启动解密](../../secrets/README.md#启动解密与用户目录挂载)

## sudo 密码

代理在 apollo 自行切换系统时，`scripts/activate-apollo.sh` 从 agenix secret
`apollo-sudo-password`（`~/.secrets/apollo-sudo-password`）读取 `vitus` 的密码完成
`sudo`；人工部署仍用 `just local`。风险与轮换见
[Secrets 管理](../../secrets/README.md#apollo-sudo-密码)。
