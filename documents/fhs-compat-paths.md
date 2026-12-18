# FHS 兼容路径

NixOS 的根目录只有 `/bin/sh` 和
`/usr/bin/env`。脚本、Makefile 和测试套件常按 FHS 路径调用其他系统程序，例如
`/bin/bash`、`/bin/true`、`/usr/bin/yes`、`/usr/bin/make`，这些路径在 NixOS 上默认不存在。`modules/nixos/desktop/fhs.nix`
为此把系统环境里的程序链接到这两个目录。

## 当前行为

- 模块由 `modules/nixos/desktop.nix` 引入，经 `hosts/_shared/desktop.nix`
  作用于 Apollo、Athena、Generic 三台桌面主机。
- 规则在系统构建时生成：遍历 `config.system.path`，也就是
  `/run/current-system/sw/bin`，为每个程序生成两条 tmpfiles 规则，`/bin/<程序>` 和 `/usr/bin/<程序>`
  都指向 `/run/current-system/sw/bin/<程序>`。
- 规则经 `environment.etc."tmpfiles.d/fhs-compat.conf"`
  下发，与 NixOS 自身的 tmpfiles 规则同在一个目录。切换系统和重启时由 `systemd-tmpfiles --create`
  应用。
- `/bin/sh` 和 `/usr/bin/env` 由 NixOS 激活脚本管理，模块跳过这两个名字。`L+`
  规则会替换同名目标，详见
  [systemd 的 tmpfiles.d 手册](https://www.freedesktop.org/software/systemd/man/latest/tmpfiles.d.html)。升级到将
  `/bin` 链接至 `/usr/bin` 的 NixOS 版本时，如果 `/bin`
  仍是非空目录，先备份并核对其中的文件，再进行迁移。
- `PATH` 不变。只装在用户 profile 或开发 shell 里的程序不属于系统环境，因此没有对应链接，例如
  `pip`、`bwrap`。
- 名字里带空格或 `%` 的程序被跳过，tmpfiles 会把这两种字符当作特殊语法。

## 验证

```sh
nixos-rebuild build --flake .#athena --no-link
ls -l /bin/true /usr/bin/yes /usr/bin/make
readlink /bin/sh
```

第一条不需要 root，只构建不切换。切换后执行后两条：三个链接都指向 `/run/current-system/sw/bin/`
下的程序，`/bin/sh` 仍指向 `/nix/store` 里的 bash。

## 回滚

切回上一个 generation 不会删除这些链接，tmpfiles 不清理 `L` 类规则留下的符号链接。切回后执行：

```sh
sudo find /bin /usr/bin -maxdepth 1 -type l -lname '/run/current-system/sw/bin/*' -delete
```

这条命令只删除指向当前系统的链接，保留 NixOS 自己的 `/bin/sh` 和 `/usr/bin/env`。

## 不覆盖的情况

- 沙盒内的程序。Bubblewrap 沙盒只绑定系统目录本身，`/nix/store`
  不在其中，这些链接在沙盒内悬空。需要在沙盒里运行程序的测试应使用自带的静态探针。
- 非交互 Bash 重置 `PATH`。NixOS 的 `/etc/bashrc` 会加载 `/etc/profile` 并重新导出
  `PATH`。调用方自己构造最小环境时带上 `SHLVL=1` 即可避免。
