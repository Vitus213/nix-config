# Flake 输出

`default.nix` 负责共享的模块参数、Home
Manager 集成、测试和开发环境。每个平台直接调用上游构造函数，并将主机类型汇总为
`deploymentTargets`。用 `just hosts` 查看当前目标。

| 平台入口                                           | 配置            | 构建目标                                       |
| -------------------------------------------------- | --------------- | ---------------------------------------------- |
| `x86_64-linux/default.nix` 的 `hosts`              | Apollo、Generic | `packages.x86_64-linux.<host>` 为 EFI/USB ISO  |
| 同上                                               | Athena、Hestia  | `packages.x86_64-linux.<host>` 为系统 toplevel |
| `x86_64-linux/default.nix` 的 `homeConfigurations` | Hermes          | `homeConfigurations.hermes.activationPackage`  |
| `aarch64-darwin/default.nix`                       | Artemis         | `darwinConfigurations.artemis.system`          |

四台 NixOS 主机都提供 `nixosConfigurations.<host>.config.system.build.toplevel`。`just local build`
构建本机系统。需要安装介质时使用 `nix build .#apollo` 或 `nix build .#generic`。

## 增加 NixOS 主机

在 `hosts` 属性集中增加一项。键名就是主机名，`dir` 指向含 `default.nix` 和 `home.nix`
的目录。桌面主机用 `profile = desktop`，终端配置参考 Hestia。`personal` 默认关闭，设为 `true`
才导入个人密钥模块。`iso` 默认关闭，设为 `true` 才导出安装镜像。硬件与专用服务写在
[hosts](../hosts/README.md)。

## 增加行为测试

在 `<system>/tests/<名称>/` 里放 `expr.nix` 和 `expected.nix`。两者接收
`{ lib, myvars, outputs, ... }`，`outputs` 是当前平台的输出。只声明需要的参数，保留
`...`。新文件需纳入 Git 才能进入 flake。

`just test linux` 和 `just test darwin` 分别求值 `evalTestsBySystem.<system>`。`just test` 断言
`evalTests`，空测试目录会失败。每个平台还提供
`checks.<system>.eval-tests`。失败信息包括测试名、预期值和实际值。CI 只检查公开字段，避免强制求值私库路径或完整系统。

求值用例禁止读取需要构建的文件。平台专属的产物检查放在该平台的 `checks` 下，例如 Linux 的
`pam-files`。部署脚本的隔离测试用 `just test deploy` 单独运行，默认也包含在 `just test` 中。

部署模式与回滚见[主机共享配置](../documents/host-shared-modules.md)。
