# 公共 Nix 辅助函数

`default.nix` 导出两类辅助函数（经 `mylib` 注入各模块）：

- `mylib.scanPaths`：在模块入口中使用 `imports = mylib.scanPaths ./.;` 时，按名称顺序导入当前目录中
  `default.nix` 以外的 `.nix` 文件，以及包含 `default.nix` 的子目录（不含 `default.nix`
  的普通或空子目录会被忽略）。
- `mylib.mkBackupExistingScript`：生成 Home Manager activation 阶段的统一备份脚本，供
  `home/base/core/{npm,git,secrets-links}.nix` 与 `home/base/gui/zed.nix`
  在接管非托管文件前安全备份为 `*.home-manager.backup`。

不希望自动导入的辅助表达式放在扫描范围外。平台和主机由 [outputs](../outputs/README.md)
显式登记，主机专用逻辑留在 [hosts](../hosts/README.md)。
