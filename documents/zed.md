# Zed 编辑器

本文记录 Zed 在 Linux 桌面与 macOS 上的安装入口、`settings.json`
的托管方式、ESLint 语言服务器为什么改用 nixpkgs 预编译包，以及 Rust 解析与跳转的配置和验证。Delta 是独立应用，见
[Delta（Zed 团队的 agent 协作环境）](./delta.md)。

## 安装与配置入口

| 组件              | 版本                                                           | 来源与位置                                                                        |
| ----------------- | -------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| Zed（Linux）      | `1.32.0`                                                       | `pkgs.zed-editor`（主 nixpkgs），`home/linux/gui/base/editors.nix`                |
| Zed（macOS）      | 随 Homebrew cask `zed`                                         | `modules/darwin/apps.nix`                                                         |
| ESLint 语言服务器 | 服务器 `3.0.34`，包 `vscode-langservers-extracted 1.143.17232` | `pkgs.vscode-langservers-extracted`，`bin/vscode-eslint-language-server`（Linux） |
| rust-analyzer     | `2026-12-07`                                                   | `pkgs.rust-analyzer`，经启动器 `zed-rust-analyzer` 启动，见下文                   |
| clangd（macOS）   | `21.0.0`（Apple clangd）                                       | Command Line Tools，`/Library/Developer/CommandLineTools/usr/bin/clangd`，见下文  |

- Linux 的 `home/linux/gui/base/editors.nix` 加入 `pkgs.zed-editor`，共享的
  `home/base/tui/editors/packages.nix` 提供
  `pkgs.vscode-langservers-extracted`；Zed 的 CLI 在 nixpkgs 里叫 `zeditor`，没有 `zed` 命令。
- **`settings.json` 的托管逻辑在 `home/base/gui/zed.nix`，Linux 与 macOS 共用。**
  各平台只声明文件：Linux 是
  `modules.zed.settingsFile = "home/linux/gui/base/zed-settings.json"`，macOS 是
  `home/darwin/zed-settings.json`。Home Manager 用 `mkOutOfStoreSymlink` 把
  `~/.config/zed/settings.json`
  链接到仓库内的可写文件。Zed 的 GUI 会直接改写这个文件保存偏好（主题、开关等），放进只读 store 会让这类保存失败（NixOS
  Wiki 的 Zed 页面同样注明），所以沿用 niri、Noctalia、AeroSpace 的做法链接到仓库内的可写文件；Zed 写入后仓库会出现 diff，提交时由 Prettier
  hook 统一格式。
- 该文件是 JSONC，允许 `//` 注释；为通过 Prettier 检查不保留尾随逗号。
- Linux 端界面字号为 13，编辑区字号为 16。主题跟随系统，浅色用 One Light，深色用 Catppuccin
  Mocha。Zed 自动安装 `catppuccin` 扩展。切换系统外观后可在主题选择器核对当前主题。要恢复旧设置，将
  `ui_font_size`、`buffer_font_size` 分别改回 16 和 15，深色主题改回 One
  Dark，移除该扩展的自动安装项。
- 首次接管沿用 npmrc 的做法：`xdg.configFile` 设 `force = true`，
  `home.activation.backupExistingZedSettings` 在 `writeBoundary` 与 `linkGeneration`
  之间执行，本机已有非托管文件或软链时改名为
  `settings.json.home-manager.backup`（已有备份则拒绝激活），已是 Home Manager 链接时跳过。
- macOS 的 `zed-settings.json`
  的起点是 artemis 上原有的本机设置（面板停靠、主题、自动装 nix 扩展），只增加了 rust-analyzer 的启动器路径。

## ESLint 语言服务器

Zed `1.28.1` 自带的 `eslint`
适配器（`crates/languages/src/eslint.rs`）不做 PATH 查找：首次打开 JS/TS 文件时从 GitHub 下载
`microsoft/vscode-eslint` 的 `release/3.0.24` 源码包到
`~/.local/share/zed/languages/eslint/vscode-eslint-3.0.24`，再执行 `npm install` 与
`npm run compile`。2026-12-03 在 apollo 上这一步失败：

```text
downloading release from https://github.com/microsoft/vscode-eslint/archive/refs/tags/release%2F3.0.24.tar.gz
peer closed connection without sending TLS close_notify
```

现在 `zed-settings.json` 固定使用本机包：

```json
"lsp": {
  "eslint": {
    "binary": {
      "path": "/etc/profiles/per-user/vitus/bin/vscode-eslint-language-server",
      "arguments": ["--stdio"]
    }
  }
}
```

- `lsp.<name>.binary.path` 一旦设置，Zed 在 `crates/project/src/lsp_store.rs` 的
  `get_language_server_binary` 里直接用该路径和 `arguments` 启动服务器，不再进入下载器。
- 路径是 Home
  Manager 用户 profile（`/etc/profiles/per-user/<user>/bin`），跨 generation 稳定；Zed 自动找到的
  `vscode-json-language-server`、`yaml-language-server` 用的也是这条路径。`zed-settings.json`
  是静态文件，无法插入 Nix 表达式，所以不写 store 路径；用户名 `vitus`
  写死在文件里，换用户名时同步修改。
- nixpkgs 的 `vscode-eslint-language-server` 是 `makeBinaryWrapper` 生成的 ELF 包装器，用
  `nodejs-slim 24.22.2` 执行 `dbaeumer.vscode-eslint` 扩展里的 `eslintServer.js`（服务器
  `3.0.34`，比 Zed `1.28.1` 期望的 `3.0.24` 新），不附加 `--stdio`，所以必须显式传。
- 服务器按文件所在目录加载项目自己的 `eslint`（需安装在项目
  `node_modules`）；初始化参数和工作区配置由 Zed 侧生成，不需要额外设置。

## C++：clangd 与 Apple 工具链

Zed 自带的 clangd 适配器不下载二进制，按 `PATH` 查找 user-installed 的 `clangd`。Artemis 的 `PATH`
里首先是 `/etc/profiles/per-user/vitus/bin`，找到的是 nixpkgs `clang-tools 21.1.8`
的 wrapper：它把 Nix 的 libc++、libc 头文件目录导出到 `CPLUS_INCLUDE_PATH`、`CPATH`，再执行
`clangd-unwrapped`。解析 Apple SDK 的 C++ 文件时 `<string>` 取到 Nix 的 libc++、`<sys/types.h>`
取到 CLT 的 SDK，`clangd --check` 报
`unknown type name '__int64_t'`、`no member named 'value' in 'std::is_same<char, char>'`
等 5 个错误并以 `fatal_too_many_errors` 终止。给 wrapper 传
`--query-driver=/usr/bin/clang++`（跳过路径注入）和
`--resource-dir=/Library/Developer/CommandLineTools/usr/lib/clang/21`（改用 Apple 的 builtin 头）之后仍是 5 个错误，所以 macOS 直接固定到 Apple 自带的 clangd：

```json
"lsp": {
  "clangd": {
    "binary": {
      "path": "/Library/Developer/CommandLineTools/usr/bin/clangd"
    }
  }
}
```

- 该 clangd 随 Command Line Tools 安装（`Apple clangd version 21.0.0 (clang-2100.1.1.101)`），与
  `/usr/bin/clang++`、SDK 的 libc++ 是同一套头文件；路径不带版本号，CLT 升级后不变。同一个
  `main.cpp` 用它 `--check` 是 `0 errors`。
- Linux 不设此项：NixOS 上 `PATH` 里的 clangd 与 nixpkgs 的 libc++ 配套。
- 项目侧要有编译数据库：CMake 设 `CMAKE_EXPORT_COMPILE_COMMANDS=ON`，仓库根的 `.clangd` 写
  `CompileFlags.CompilationDatabase: build`。示例仓库 `~/work/cpptest`（C++20，CMake 在 macOS 默认
  `/usr/bin/clang++`，`.zed/tasks.json` 提供“构建 C++”和“运行 cpptest”）。
- 新 worktree 第一次在 Zed 里打开要点击信任，之前不启动语言服务器、不加载 `.zed/tasks.json` （日志
  `Worktree "…" is not trusted`）。
- 直接编辑仓库里的 `home/darwin/zed-settings.json`
  后，Zed 不一定重载：2026-12-23 改完后 Zed 仍按旧设置启动了 Nix 的 clangd；`touch -h ~/.config/zed/settings.json`
  更新这条 symlink 本身后，日志出现 `stopping language server clangd`
  并以新路径重启。Zed 自己通过 GUI 写设置时走的就是 symlink 路径，会触发重载。

## Rust：解析与跳转

Rust 工具链（`rustc`、`cargo`、`rust-analyzer`、`rustfmt`、`clippy`）在
`home/base/tui/dev-tools.nix`，三台机器都装，来自同一份 nixpkgs；`rust-analyzer`
包的 wrapper 提供匹配的标准库源码（`RUST_SRC_PATH`）。

Zed 默认会在 `PATH` 上找
`rust-analyzer`，但这样拿到的永远是系统工具链和系统环境。boxlite 这类项目自带
`flake.nix`，它的 devShell 才提供项目要用的工具链、`clang`（`LIBCLANG_PATH`）和
`pkg-config`；脱离这个环境，rust-analyzer 会报 “Failed to run build scripts of some
packages”，涉及这些 crate 的符号就无法解析和跳转。

两个平台的 `zed-settings.json` 因此都把 rust-analyzer 指到启动器：

```json
"lsp": {
  "rust-analyzer": {
    "binary": {
      "path": "/etc/profiles/per-user/vitus/bin/zed-rust-analyzer"
    }
  }
}
```

启动器由 `home/base/gui/zed.nix` 生成，逻辑是：

1. Zed 以项目根目录为工作目录启动语言服务器。启动器从当前目录向上找最近的
   `flake.nix`，到 git 顶层为止，不借用上层目录的环境。
2. 项目带 `flake.nix` 时，用 `nix print-dev-env`
   取出 devShell 环境并在启动 rust-analyzer 前载入。这条命令会先构建 devShell 的输入，输出的最后一行是
   `eval "${shellHook:-}"`，所以 `shellHook` 只在载入环境时执行一次。nix 调用带
   `--no-update-lock-file`，不会改项目的 `flake.lock`。
3. 项目不带 `flake.nix` 或 nix 命令失败（比如 `flake.nix` 新增了输入而 `flake.lock`
   还没更新）时，运行系统的 rust-analyzer。nix 的报错会进入 Zed 的语言服务器日志。
4. 回退到系统 rust-analyzer 时，macOS 先载入一份基础环境：构建期把 `libiconv`、`clang`、`cmake`、
   `gnumake`、`lld`、`pkg-config`、`protobuf` 的 stdenv 环境导出成文件，用法与 `nix print-dev-env`
   的输出相同，同样忽略 `HOME`、证书、`NIX_ENFORCE_PURITY` 等变量而保留调用方的值。裸环境里 cargo 替
   `-sys` crate 跑 build script 会因为找不到 `libiconv`
   全部失败。项目还要别的工具时，仍由项目自己的 devShell 提供。Linux 不需要，直接运行。
5. 设置 `ZED_RUST_ANALYZER_NO_NIX=1` 时跳过上面两步，直接运行系统的 rust-analyzer。
6. devShell 的 `shellHook` 输出改走 stderr，stdout 只留给 LSP 协议。

- 单个项目想绕过启动器，在该项目的 `.zed/settings.json` 里把 `lsp.rust-analyzer.binary.path`
  改成别的绝对路径；项目设置优先于全局设置。
- 项目带 `.envrc` 时 Zed 自己的 direnv 集成仍然生效（`load_direnv` 默认 `direct`，`direnv` 与
  `nix-direnv` 已装）。

## 验证

```bash
nix eval --raw .#nixosConfigurations.apollo.pkgs.zed-editor.version # 1.32.0
readlink ~/.config/zed/settings.json # 指向 store 链接，readlink -f 得到仓库内 zed-settings.json
zed-rust-analyzer --version # rust-analyzer 2026-12-07
# 用 zeditor 打开一个项目内的 JS/TS 文件后：
grep -n 'vscode-eslint-language-server\|ESLint server running' ~/.local/share/zed/logs/Zed.log
# 用 zeditor 打开一个 Rust 文件后：
grep -n 'zed-rust-analyzer' ~/.local/share/zed/logs/Zed.log
```

2026-12-03 apollo 实测 ESLint：先用普通文件写入 settings 验证，随后随 generation 102 切换为 Home
Manager 链接。`Zed.log` 记录
`starting language server process. binary path: "/etc/profiles/per-user/vitus/bin/vscode-eslint-language-server", args: ["--stdio"]`，服务器输出
`ESLint server running in node v24.22.2`，并对 boxlite 的 `config.ts` 上报 `eslint/status` 为
`state: 1`（校验成功）。同一日志里 `package-version-server` 因 GitHub
API 未认证限流返回 403 启动失败，与 ESLint 无关，本文未处理。

2026-12-12 athena 实测 Rust：按 Zed 的方式启动 `/etc/profiles/per-user/vitus/bin/zed-rust-analyzer`
（标准 LSP 分帧），依次发 `initialize`、`textDocument/definition`：

| 场景                                                    | 工作区内跳转                                   | 跳到标准库源码                               |
| ------------------------------------------------------- | ---------------------------------------------- | -------------------------------------------- |
| 不带 `flake.nix` 的项目                                 | 通过，落到 `src/a.rs`                          | 通过，落到 `rust-lib-src`                    |
| 带 `flake.nix` 的项目                                   | 通过，启动多花约 1.4 秒                        | 通过                                         |
| devShell 把 `RUST_SRC_PATH` 指到不存在的路径            | 通过                                           | 失败，日志出现 `can't load standard library` |
| 同上，另设 `ZED_RUST_ANALYZER_NO_NIX=1`                 | 通过                                           | 通过                                         |
| boxlite 工作树（athena，经 devShell）                   | 通过，14 秒内落到 `src/shared/src/errors.rs`   | 未测                                         |
| boxlite 主检出（apollo，经 devShell）                   | 通过，13 秒内落到 `src/shared/src/errors.rs`   | 未测                                         |
| boxlite 检出（artemis，无 darwin devShell，走基础环境） | 通过，全新 `target` 时 26 秒，缓存就绪后 32 秒 | 未测                                         |

第三、四行说明 devShell 的环境确实作用到了 rust-analyzer 上，且逃生开关有效。

最后三行是跨 crate 的跳转：`src/boxlite/src/db/base_disk.rs` 上的 `BoxliteError`。Apollo 的
`~/work/boxlite/.zed/settings.json` 原来用 `binary`
段把 rust-analyzer 钉到一个固定的 nix 环境，项目设置会压过全局启动器；该段已删去，原文件留作
`settings.json.bak-20261212`。

Artemis 在切换后测了不带 `flake.nix` 的项目和 `~/work/bl-main`。前者在 `PATH` 上有 `cargo`、`rustc`
时两项跳转都通过，没有时两项都失败；Zed 从登录 shell 取 `PATH`，其中含
`/etc/profiles/per-user/vitus/bin`。后者的 flake 没有 darwin
devShell，启动器回退并载入 macOS 基础环境，`BoxliteError` 跳到 `src/shared/src/errors.rs`
的用时：全新 `target` 时 26 秒；已有 `target`
上环境变化后的第一次是 131 秒（libkrunfw 等原生依赖重新构建），之后是 32 秒。基础环境解决的是 build
script。在全新 `target`
上，让 rust-analyzer 在返回跳转后再跑 150 秒统计：直接运行系统的 rust-analyzer 时有 9 个 build
script 编译失败（`cc` 找不到 `libiconv`：`aws-lc-sys`、`boxlite`、`boxlite-c`、
`boxlite-shared`、`e2fsprogs-sys`、`libkrun-sys`、`libsqlite3-sys`、`ring`、`zstd-sys`），走启动器时编译失败和运行时 panic 都是 0。跳转在 build
script 跑完之前就能返回，只看跳转耗时看不出这个差别。

## 回滚

删除 `modules.zed.settingsFile`
声明、`home/base/gui/zed.nix`、`home/linux/gui/base/zed-settings.json` 和
`home/darwin/zed-settings.json`，执行常规部署；Home Manager 会移除链接，再把
`~/.config/zed/settings.json.home-manager.backup` 改回
`settings.json`。只想关掉 devShell 载入时，删掉两个 `zed-settings.json` 里的 `lsp.rust-analyzer`
段，Zed 会回到在 `PATH` 上找 rust-analyzer 的默认行为。

## 参考

- Zed 文档：<https://zed.dev/docs/configuring-languages>（`lsp.<name>.binary`）、<https://zed.dev/docs/languages/rust>
- NixOS Wiki Zed：<https://wiki.nixos.org/wiki/Zed>
- nixpkgs
  `vscode-langservers-extracted`：<https://github.com/NixOS/nixpkgs/blob/master/pkgs/by-name/vs/vscode-langservers-extracted/package.nix>
