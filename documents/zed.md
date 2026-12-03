# Zed 编辑器

本文记录 Zed 在 Linux 桌面上的安装入口、`settings.json`
的托管方式，以及 ESLint 语言服务器为什么改用 nixpkgs 预编译包。Delta 是独立应用，见
[Delta（Zed 团队的 agent 协作环境）](./delta.md)。

## 安装与配置入口

| 组件              | 版本                                                           | 来源与位置                                                               |
| ----------------- | -------------------------------------------------------------- | ------------------------------------------------------------------------ |
| Zed               | `1.28.1`                                                       | `pkgs.zed-editor`（主 nixpkgs），`home/linux/gui/base/editors.nix`       |
| ESLint 语言服务器 | 服务器 `3.0.34`，包 `vscode-langservers-extracted 1.143.17232` | `pkgs.vscode-langservers-extracted`，`bin/vscode-eslint-language-server` |

- `editors.nix` 把 `pkgs.zed-editor` 与 `pkgs.vscode-langservers-extracted` 加入
  `home.packages`；Zed 的 CLI 在 nixpkgs 里叫 `zeditor`，没有 `zed` 命令。
- `~/.config/zed/settings.json` 由 Home Manager 用 `mkOutOfStoreSymlink` 链接到仓库内
  `home/linux/gui/base/zed-settings.json`。Zed 的 GUI 会直接改写这个文件保存偏好（主题、开关等），放进只读 store 会让这类保存失败（NixOS
  Wiki 的 Zed 页面同样注明），所以沿用 niri、Noctalia、AeroSpace 的做法链接到仓库内的可写文件；Zed 写入后仓库会出现 diff，提交时由 Prettier
  hook 统一格式。
- 该文件是 JSONC，允许 `//` 注释；为通过 Prettier 检查不保留尾随逗号。
- 首次接管沿用 npmrc 的做法：`xdg.configFile` 设
  `force = true`，`home.activation.backupExistingZedSettings` 在 `writeBoundary` 与 `linkGeneration`
  之间执行，本机已有非托管文件或软链时改名为
  `settings.json.home-manager.backup`（已有备份则拒绝激活），已是 Home
  Manager 链接时跳过。athena、generic 首次部署同样走这一步，需要时自行把备份里的本机设置合并进仓库文件。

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

## 验证

```bash
nix eval --raw .#nixosConfigurations.apollo.pkgs.zed-editor.version # 1.28.1
readlink ~/.config/zed/settings.json # 指向 store 链接，readlink -f 得到仓库内 zed-settings.json
# 用 zeditor 打开一个项目内的 JS/TS 文件后：
grep -n 'vscode-eslint-language-server\|ESLint server running' ~/.local/share/zed/logs/Zed.log
```

2026-12-03 apollo 实测：先用普通文件写入 settings 验证，随后随 generation 102 切换为 Home
Manager 链接。`Zed.log` 记录
`starting language server process. binary path: "/etc/profiles/per-user/vitus/bin/vscode-eslint-language-server", args: ["--stdio"]`，服务器输出
`ESLint server running in node v24.22.2`，并对 boxlite 的 `config.ts` 上报 `eslint/status` 为
`state: 1`（校验成功）。同一日志里 `package-version-server` 因 GitHub
API 未认证限流返回 403 启动失败，与 ESLint 无关，本文未处理。

## 回滚

删除 `editors.nix` 中的 `xdg.configFile."zed/settings.json"`、`backupExistingZedSettings` 与
`pkgs.vscode-langservers-extracted`，执行 `just local`；Home Manager 会移除链接，再把
`~/.config/zed/settings.json.home-manager.backup` 改回 `settings.json`。

## 参考

- Zed 文档：<https://zed.dev/docs/configuring-languages>（`lsp.<name>.binary`）
- NixOS Wiki Zed：<https://wiki.nixos.org/wiki/Zed>
- nixpkgs
  `vscode-langservers-extracted`：<https://github.com/NixOS/nixpkgs/blob/master/pkgs/by-name/vs/vscode-langservers-extracted/package.nix>
