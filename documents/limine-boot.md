# Limine 引导方案

Apollo 和 Athena 使用 NixOS 的 Limine 模块。开机默认选中
`NixOS`，两秒后自动启动。按方向键停止倒计时，按 Enter 启动选中项或展开
`NixOS generations`。目录按新到旧排列，包含当前代。选择旧代只影响本次启动。

| 主机   | 菜单顺序                                           | 代数上限 | `/boot` 所在 ESP                             |
| ------ | -------------------------------------------------- | -------- | -------------------------------------------- |
| Apollo | NixOS、NixOS generations、Windows、Arch (Fanxiang) | 5        | Intel SSDSC2KB960G8，`C799-4063`             |
| Athena | NixOS、NixOS generations、Windows                  | 3        | Fanxiang S790C，与 Windows 共用，`E394-2F85` |

## 配置与外观

`hosts/_shared/limine.nix` 启用
`boot.loader.limine`，关闭 GRUB 和 systemd-boot。浅色渐变背景和图标字体都在构建时生成，无需下载外部主题。背景上显示主机名和纵向菜单。雪花、回退时钟、四格窗和山峰分别对应 NixOS、历史版本、Windows 和 Arch。选中项的深蓝色图标与标题一起反白。底部显示内核版本和日期，首项还显示系统代号。

菜单优先使用 1920×1080 和两倍字号。固件没有该模式时由 Limine 选择可用分辨率，不影响进入系统后的显示设置。图标使用随菜单安装的单色位图字体，详见[主题与 UEFI 调研](./limine-research.md)。

`hosts/olympians-{apollo,athena}/default.nix` 分别设置 `boot.loader.limine.maxGenerations` 和
`extraEntries`。更新内核时先看[内核策略](./nixos-kernel.md)。两台主机都按 GPT 分区 GUID 查找目标 EFI 文件，NVMe 编号变化不影响选择。重建分区后用
`lsblk -o MODEL,PATH,UUID,PARTUUID` 核对。

| 系统                                                | ESP 的 PARTUUID                        | 目标程序                           |
| --------------------------------------------------- | -------------------------------------- | ---------------------------------- |
| Apollo Windows，ZHITAI Ti600                        | `8de23719-2dee-4179-a6c4-033a2f39df32` | `\EFI\Microsoft\Boot\bootmgfw.efi` |
| Apollo [Arch](./fanxiang-arch.md)，Fanxiang S500Pro | `d622b8d9-1955-4025-b242-c9147a7fa67d` | `\EFI\arch\grubx64.efi`            |
| Athena Windows，Fanxiang S790C                      | `5c42c1e7-9083-4bcb-9c93-1afc574f0744` | `\EFI\Microsoft\Boot\bootmgfw.efi` |

## 固件启动项

- NVRAM 中的 `Limine` 指向
  `\EFI\limine\BOOTX64.EFI`。Apollo 只向 Intel 的 ESP 安装，Athena 保留同分区内的 `EFI/Microsoft`。
- 每次安装时，`extraInstallCommands` 折叠代目录，并将正式 EFI 文件同步到
  `\EFI\BOOT\BOOTX64.EFI`。两者都读 `\limine\limine.conf`。不要在程序同目录放另一份
  `limine.conf`，它的优先级更高。
- 两机的 Secure Boot 和 `enrollConfig`
  均关闭。启用配置摘要之前需把折叠目录移到摘要生成之前。内核、initrd 和壁纸继续使用安装器生成的校验值。
- 如果固件重置后直接启动 Windows，开机按 F11 选对应的 UEFI 磁盘入口。进入 NixOS 后用
  `sudo nixos-rebuild boot --install-bootloader --flake .#<host>`
  重新安装，核对 BootOrder。固件可能优先尝试其他有效项。

## Athena 的 ESP 空间

共享 ESP 只有 300
MiB。Limine 在各代之间复用相同的内核和 initrd，安装器先写新文件，再清理废弃文件。升级前用
`df -h /boot`、`sudo du -h --max-depth=2 /boot` 确认能容纳一整套新文件。`EFI/nixos` 和 `loader`
属于早期 systemd-boot 安装。腾出空间前先验证实机重启和备份，保留
`EFI/Microsoft`、`EFI/limine`、`EFI/BOOT` 与 `limine`。

## 双系统时间校准

`time.hardwareClockInLocalTime = true`
只规定 NixOS 如何解释 RTC，不会把已经按 UTC 保存的 RTC 自动改写为本地时间。首次启用该选项后，如果
`timedatectl status` 中的 `RTC time` 仍比 `Local time` 少 8 小时，先确认
`System clock synchronized: yes`，再执行一次：

```bash
sudo hwclock --systohc --localtime --noadjfile
```

该命令把当前已由 NTP 同步的系统本地时间写入硬件时钟。NixOS 的 `/etc/adjtime` 来自只读的 Nix
store；`--noadjfile` 跳过该文件，而 `--localtime` 已在命令行明确指定 RTC 使用本地时间。随后执行：

```bash
timedatectl status
sudo hwclock --show --localtime --noadjfile
```

`RTC time` 应与 `Local time` 一致，`RTC in local TZ` 应为
`yes`。重启到 Windows 后再使用“设置 > 时间和语言 > 日期和时间 > 立即同步”校验 Windows 时间。

这是兼容 Windows 默认 RTC 行为的方案。systemd 会警告本地 RTC 模式不能完整处理时区和夏令时变化；当前时区固定为
`Asia/Shanghai`，没有夏令时。如果以后让 Windows 通过 `RealTimeIsUniversal` 使用 UTC，应同时删除
`time.hardwareClockInLocalTime = true`，避免两边再次采用不同约定。

## 验证步骤

在仓库根目录执行。下列命令适用于已安装的这两台主机。

```bash
host=$(hostname)
nix eval ".#nixosConfigurations.$host.config.boot.loader.limine.maxGenerations"
nix build ".#nixosConfigurations.$host.config.system.build.installBootLoader" --no-link
sudo grep -E '^(timeout:|default_entry:|term_font|/|[[:space:]]*path:)' /boot/limine/limine.conf
sudo b2sum /boot/limine/menu.f20
sudo cmp /boot/EFI/limine/BOOTX64.EFI /boot/EFI/BOOT/BOOTX64.EFI
sudo "$(nix build --no-link --print-out-paths ".#nixosConfigurations.$host.pkgs.efibootmgr")/bin/efibootmgr" -v
```

检查 `default_entry: 1`、`timeout: 2`、菜单顺序和代数。`term_font` 中 `#` 后的摘要应与 `b2sum`
一致。普通终端会把标题前的图标显示为一对线框字符。两个 EFI 文件应相同，`BootOrder`
首项应指向目标 ESP 上的 Limine。`BootCurrent` 只反映本次开机经过的固件入口。重启后核对
`BootCurrent`、`readlink -f /run/booted-system` 和 `systemd-analyze`，并分别试启动其他系统。

## 回滚方式

1. 新系统无法启动时，展开 `NixOS generations`
   选上一代。固件中找不到 Limine 时，按 F11 选 Apollo 的 Intel 盘或 Athena 的 Fanxiang
   S790C 的 UEFI 入口，尝试从 `\EFI\BOOT\BOOTX64.EFI` 启动。Windows Boot Manager 和 Apollo 的 `arch`
   仍可独立启动。
2. 两个入口共用同一份菜单。若配置损坏，可从 NixOS 安装介质启动，挂载根分区和对应的 ESP，进入
   `nixos-enter` 后按上文重新安装引导器。也可从 Apollo 的
   `/persistent/var/backups/apollo-limine-20261217/` 或 Athena 的
   `/var/backups/athena-limine-20261217/` 取出 `limine.tar`。先执行
   `sha256sum -c limine.sha256`，解包到临时目录，确认对应系统代仍在，再按需恢复
   `EFI/limine`、`EFI/BOOT/BOOTX64.EFI` 和 `limine`。不要覆盖 Windows 的目录。
3. 需要长期回退时，在仍保有之前系统代的主机上用 `sudo nixos-rebuild switch --rollback`
   回到上一代，再核对固件顺序。切换到迁移前的系统代会重新安装当时的引导器。

更早的 ESP 备份包括 Apollo 的 `/persistent/var/backups/intel-esp-2026-12-03.tar.gz`，以及 Athena 的
`/var/backups/athena-esp-2026-12-04.tar.gz` 和
`/var/backups/athena-esp-before-cleanup-20261205-034721.tar.gz`。
