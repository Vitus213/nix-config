# 主机配置

这个目录存放所有主机相关配置，包括 NixOS、nix-darwin 和独立 home-manager 主机。

## 当前主机

### 物理机

| 主机      | 平台  | 硬件                                | 用途                      | 状态   |
| --------- | ----- | ----------------------------------- | ------------------------- | ------ |
| `apollo`  | NixOS | Ryzen 5 5600 + RTX 3070 LHR         | 主力桌面、游戏、日常使用  | 使用中 |
| `generic` | NixOS | 部署前替换硬件配置                  | 通用桌面模板              | 模板   |
| `athena`  | NixOS | i5-12400F + RTX 4060                | 开发机 + 家庭服务（niri） | 使用中 |
| `artemis` | macOS | MacBook Pro 2024 14-inch M4 Pro 48G | 自用笔记本                | 使用中 |

### WSL 主机

| 主机     | 平台      | 硬件 | 用途                           | 状态   |
| -------- | --------- | ---- | ------------------------------ | ------ |
| `hestia` | NixOS-WSL | -    | Windows WSL 终端主机（无桌面） | 使用中 |

### 其他入口

- `hermes` 是 Ubuntu 上的独立 home-manager 配置

## 命名规则

| 目录前缀      | 含义                               | 例子                                    |
| ------------- | ---------------------------------- | --------------------------------------- |
| `olympians-*` | 以希腊神话命名的 Linux 主机        | `olympians-apollo`、`olympians-generic` |
| `darwin-*`    | macOS（nix-darwin）主机            | `darwin-artemis`                        |
| 无前缀        | 特殊形态主机                       | `hestia`（NixOS-WSL）                   |
| `_shared/`    | 多台主机共享的片段，不对应具体机器 | `preservation.nix`、`nvidia.nix`        |

flake output 名去掉前缀：`hosts/olympians-apollo` → `.#apollo`，`hosts/darwin-artemis` →
`.#artemis`。

注意 `olympians-hermes/` 只有 `home.nix`：`hermes` 是 Ubuntu 上的**独立 home-manager**，由
`outputs/x86_64-linux/default.nix` 生成 `homeConfigurations.hermes`。

## 添加新主机

最稳妥的方式是复制一个相近主机目录，再逐项调整。不要只改 hostname 后直接部署。

WSL 主机不需要 `hardware-configuration.nix`：改为导入 `nixos-wsl` 模块并设置 `wsl.enable` /
`wsl.defaultUser`，参考 `hosts/hestia/`。

### 基本步骤

1. 在 `hosts/` 下创建新目录，例如 `hosts/olympians-<name>/`
2. 放入当前机器生成的 `hardware-configuration.nix`
3. 编写 `default.nix`，导入硬件配置、主机专用模块和可选的 `hosts/_shared/preservation.nix`
4. 添加 `home.nix`，桌面主机同时准备 `niri-hardware.kdl`
5. 在 `outputs/<system>/default.nix` 中登记主机，NixOS 的 `hosts` 键名决定主机名，见
   [outputs](../outputs/README.md)
6. 如需固定网络信息，在 `vars/networking.nix` 中补充主机地址

### 常用模板

- 桌面 NixOS: 参考 `olympians-apollo/`
- 无个人 secrets 的通用桌面 NixOS: 参考 `olympians-generic/`
- macOS: 参考 `darwin-artemis/`
- preservation: 参考 `hosts/_shared/preservation.nix`

## 相关文档

- [全新 NixOS + preservation 部署流程](../documents/fresh-nixos-preservation-deploy.md)
- [通用 NixOS 桌面 Host](../documents/generic-nixos-host.md)
- [hestia（NixOS-WSL 终端主机）](../documents/hestia-wsl.md)
- [主机共享模块 `_shared/`](../documents/host-shared-modules.md)
- [rEFInd 启动配置](../documents/refind-boot.md)
- [NixOS 内核策略](../documents/nixos-kernel.md)
