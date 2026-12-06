# Go、Rust、Java、Python 与 CUDA 开发环境

四种语言的安装声明集中在 `home/base/tui/dev-tools.nix`，由 Home Manager 管理，版本跟随 `flake.lock`
的主 `nixpkgs`。参考 ryan4yin 的 Nixpkgs 工具链组合，不引入额外的语言版本管理器。

## 主机与安装内容

Apollo、Athena 提供完整的四种环境。原来放在 `home/base/tui/editors/packages.nix`
的 Python、Rust 已迁入开发工具文件，所有原有主机继续安装它们；Go 和配套工具在
`osConfig.networking.hostName` 为 `apollo`、`athena`、`artemis` 时启用，Java 仍只在
`apollo`、`athena` 启用。

| 语言   | 当前版本              | 安装内容                                                               |
| ------ | --------------------- | ---------------------------------------------------------------------- |
| Go     | `1.27.3`              | `go`、`gopls`、`gotools`、`delve`、`gomodifytags`、`iferr`、`impl`     |
| Rust   | `rustc 1.98.1`        | `rustc`、`cargo`、`rust-analyzer`、`rustfmt`、`clippy`                 |
| Java   | OpenJDK `21.0.12.1+1` | JDK 21 LTS、Maven `3.9.16`、Gradle `8.14.4`                            |
| Python | `3.13.15`             | Python 3.13、uv `0.13.0`、Pyright、Ruff、Black、pipx、Jupyter、IPython |

Python 保留已有的 NumPy、pandas、requests、pyquery、PyYAML、boto3 和 protobuf。 `uv`
是独立命令，不再重复放入 `python313.withPackages`。

## 路径与使用

Go 使用 `programs.go` 安装，`GOPATH` 固定为 `~/go`；Home Manager 生成
`~/.config/go/env`。新增 Go 设置写回 `programs.go.env`，避免对该只读文件执行
`go env -w`。Bash 与 Nushell 统一追加
`~/.local/bin`、`~/.cache/.bun/bin`、`~/.bun/bin`、`~/go/bin`、
`~/.cargo/bin`、`~/.npm/bin`，保留原 PATH；`go install`、`cargo install`
及用户 npm/Bun 命令可直接调用。

Rust 使用 Nixpkgs 配套组件；`rust-analyzer` 包的 wrapper 已提供标准库源码。不需要执行
`rustup component add`。需要 nightly、额外 target 或项目指定编译器时，在项目的 `devShell`
中声明相应工具链。

Java 由 `programs.java` 安装 JDK 并设置 `JAVA_HOME`；Nushell 的 `env.nu`
同样声明它，独立启动 Nushell 时也能使用。Maven、Gradle 遵循 `JAVA_HOME`。当前 Gradle
8.14.4 不能使用 Java 25 运行，因此默认选 JDK 21；已有项目优先使用其 `./mvnw`、`./gradlew`。

Python 全局环境由 Nix 管理，项目依赖放入虚拟环境，避免向只读 Nix store 安装：

```sh
uv venv --python python3 --no-python-downloads .venv
uv pip install --python .venv/bin/python requests
.venv/bin/python -c 'import requests; print(requests.__version__)'
```

Nushell 激活方式：

```nu
overlay use .venv/bin/activate.nu
```

项目有 `pyproject.toml` / `uv.lock` 时使用项目自己的 `uv sync` /
`uv run`；需要其他 Python 版本或原生库时，在 `devShell` 中声明。现有 `direnv` / `nix-direnv`
已启用，项目 `.envrc` 可使用 `use flake`，然后执行 `direnv allow`。

## CUDA C++ 开发环境

`home/base/tui/cuda/default.nix` 只为 Apollo、Athena 安装共享的 `cuda-dev` 包，定义在同目录的
`package.nix`；也可通过本仓库的 `packages.x86_64-linux.cuda-dev` 单独构建和部署。

工具链固定选择当前锁文件中的 CUDA 12.9 Update 1（`nvcc 12.9.86`、Runtime
`12.9.79`），NVCC 使用 Nixpkgs 配套的 GCC
14.4。默认 CUDA 包集为 13.4；这里选择已与 595 系列驱动匹配的 12.9，并保留旧教程 API，不修改现有内核、驱动或全局
`cudaSupport`。

安装内容为 NVCC、CUDA Runtime（含静态库）、CCCL、NVRTC、NVML 头文件、CUDA-GDB 和 Compute
Sanitizer。组件来自同一 `cudaPackages_12_9`，不下载 NVIDIA runfile，不创建
`/usr/local/cuda`。NVCC 包装器补齐拆分后的头文件、库与运行路径，并使用目标主机
`/run/opengl-driver/lib` 的真实驱动；不把 toolkit 的 stub 库当成运行驱动。

普通终端可直接编译 CUDA 小程序：

```sh
nvcc --version
nvcc -arch=native example.cu -o example
./example
```

运行 CMake、使用 NVRTC 或依赖 `CUDA_HOME` 的项目时，进入专用环境：

```sh
cuda-shell
cmake -S . -B build -DCMAKE_CUDA_ARCHITECTURES=native
cmake --build build
```

也可非交互执行
`cuda-shell -c 'cmake -S . -B build && cmake --build build'`。该命令在 Bash 子环境中设置
`CUDA_PATH`、`CUDA_HOME`、`CUDAToolkit_ROOT`、`CUDACXX`、
`CUDAHOSTCXX`，并将配套编译器及驱动/工具库加入其搜索路径；父 Bash、Nushell 的环境不变。RTX
3070 的显式架构为 `86`（NVCC `sm_86`），RTX 4060 为 `89`（NVCC `sm_89`）。

日常部署随 Home Manager；只部署 CUDA 时，可在对应主机使用用户 Nix profile：

```sh
nix build 'path:/home/vitus/nix-config#cuda-dev' --no-link
nix profile add 'path:/home/vitus/nix-config#cuda-dev'
```

用户 profile 中的 CUDA 包与 Home
Manager 声明使用相同构建定义。后续改动版本时，若之前用 profile 安装过，也需同步升级或移除该条目，避免旧 profile 工具优先于 Home
Manager。回滚可用 `nix profile history` / `nix profile rollback`；只卸载 CUDA 时先通过
`nix profile list` 确认条目，再 `nix profile remove <条目名>`。Home
Manager 的安装则从模块中移除后重新激活。

验收应包含真实 GPU 运算及完整结果校验，并分别检查默认静态 Runtime、动态 Runtime、Driver
API/NVML 链接与 CMake CUDA 工程；`nvidia-smi` 或 `nvcc --version`
单独成功不代表执行通过。仅配置编译工具链不会自动安装 PyTorch、cuDNN 或所有数学库，项目需要时在自己的 devShell 中声明。

参考：[Nixpkgs CUDA 组件与包集指南](https://github.com/NixOS/nixpkgs/blob/55bfb4d7437bd4e09ab7cba58a43bd68eb310044/doc/languages-frameworks/cuda.section.md)、
[Nixpkgs NVCC 配套编译器包装](https://github.com/NixOS/nixpkgs/blob/55bfb4d7437bd4e09ab7cba58a43bd68eb310044/pkgs/development/cuda-modules/packages/cuda_nvcc.nix)、
[CUDA 12.9 Update 1 驱动要求](https://docs.nvidia.com/cuda/archive/12.9.1/cuda-toolkit-release-notes/index.html#cuda-driver)。

### 部署状态与已验证范围

Athena 已通过用户 Nix profile 安装 CUDA 包，Bash 与 Nushell 均可直接找到 `nvcc`、
`cuda-shell`，无需切换系统或重启桌面。RTX
4060 实测通过默认静态 Runtime、动态 Runtime、统一内存与主存预取、异步分配与锁页复制、Driver API
VMM、NVML、NVRTC，以及 CMake CUDA 工程。内存用确定图案逐元素校验；动态链接确认使用
`/run/opengl-driver/lib` 的真实驱动。

Apollo 已纳入 Home Manager 声明，但当前 SSH 地址 `192.168.100.4`
不可达，尚未安装或实机验收。声明求值确认 Apollo、Athena 包含 CUDA，generic 不安装。针对三个修改/新增 Nix 文件的
`nixfmt --check`、CUDA 包构建和生成包装器的 Bash/ShellCheck 检查均通过。仓库统一 `evalTests`
触发了无关的 Catppuccin/Whiskers 构建，60 秒内未完成，不计为通过。

## 部署、验证与回滚

Athena 已于 2026-11-13 完成系统 `switch`，Home
Manager 激活成功，四种语言的实机程序均已运行。Apollo 本轮未为开发工具执行新的系统切换；后续在目标机运行
`just local`，并重新打开终端加载 `JAVA_HOME` 和新 PATH。远程部署还须同步 out-of-store 配置源，见
[Athena 部署说明](./athena-host.md#从-apollo-部署)。

已完成的验证：

- Apollo `home.path` 完整构建，提供四种语言和构建工具。
- Apollo、Athena 的完整 toplevel 求值通过，generic 未新增 Go、Java。
- 临时目录内实际执行 `go run`、`cargo run --offline`、`cargo clippy`、`javac` / `java`。
- Gradle 离线编译并运行 Java 应用；Maven 离线 `validate` 通过。
- Python 运行并导入现有常用库；uv 用声明的 Python 创建隔离环境并执行程序。
- 生成的 Nushell 环境确认 `JAVA_HOME` 和 Go/Cargo 用户命令路径；`just test` 返回
  `true`，两个修改过的 Nix 文件通过 `nixfmt --check`。

Athena 实机执行 Go、Rust、Java 程序及 Python 常用库导入均通过；当时跳过 Zellij 自动启动后，Nushell 确认
`JAVA_HOME` 有效，Go/Cargo 用户命令路径齐全。当时无 TTY 的 SSH login 曾触发 Zellij
raw-mode 错误，随后加入了交互及 stdin/stdout
TTY 条件，并完成生成配置启动与控制 PTY/非 TTY 分支验证。当前已移除该自动启动模块。Maven 验证不包含从中央仓库下载插件。

回滚时从 `dev-tools.nix`
移除对应工具及环境设置，再重新部署。不要把语言包同时放回编辑器配置而保留开发工具文件中的重复安装。项目目录、虚拟环境和语言缓存不自动删除。

## 参考

- [ryan4yin 的语言工具组合](https://github.com/ryan4yin/nix-config/blob/main/home/base/tui/editors/packages.nix)
- [Home Manager Go 模块](https://github.com/nix-community/home-manager/blob/ab97a5d09e0f2aa7339cfd35ec5824fd6653e27c/modules/programs/go.nix)
- [Home Manager Java 模块](https://github.com/nix-community/home-manager/blob/ab97a5d09e0f2aa7339cfd35ec5824fd6653e27c/modules/programs/java.nix)
- [Gradle 8.14.4 Java 兼容矩阵](https://docs.gradle.org/8.14.4/userguide/compatibility.html)
- [uv 虚拟环境](https://docs.astral.sh/uv/pip/environments/)
