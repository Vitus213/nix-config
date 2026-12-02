# rEFInd 引导方案

本文记录 `apollo`
的引导链：rEFInd 装 Intel 盘的 ESP 上，管理 NixOS 本身的多代 generation，并链式启动 ZHITAI 盘上的 Windows 与梵想盘上的 Arch。梵想盘那套 Arch 的来历见[梵想盘 Arch 玩具系统](./fanxiang-arch.md)。

## 实机布局

| 磁盘                                       | 分区                                                             | 内容                       | 引导文件                                                             |
| ------------------------------------------ | ---------------------------------------------------------------- | -------------------------- | -------------------------------------------------------------------- |
| `INTEL SSDSC2KB960G8`（`/dev/sda`，SATA）  | `sda1` ESP，FAT32，UUID `C799-4063`，挂载到 `/boot`              | rEFInd、内核、initrd、主题 | `\EFI\refind\BOOTX64.EFI`（主入口），`\EFI\BOOT\BOOTX64.EFI`（兜底） |
| 同上                                       | `sda2` ext4，UUID `83ef9088-…`                                   | NixOS 根分区               | —                                                                    |
| `Fanxiang S500Pro 256GB`（`/dev/nvme0n1`） | `nvme0n1p1` ESP，PARTUUID `d622b8d9-1955-4025-b242-c9147a7fa67d` | Arch 的 GRUB               | `\EFI\arch\grubx64.efi`，`\EFI\BOOT\BOOTX64.EFI`                     |
| 同上                                       | `nvme0n1p2` ext4                                                 | Arch 根分区                | —                                                                    |
| `ZHITAI Ti600 1TB`（`/dev/nvme1n1`）       | `nvme1n1p1` ESP，PARTUUID `8de23719-2dee-4179-a6c4-033a2f39df32` | Windows Boot Manager       | `\EFI\Microsoft\Boot\bootmgfw.efi`                                   |

只写 Intel ESP，不改 Windows 和 Arch 自己的 ESP。Secure Boot 关闭。Intel ESP 上只留 `\EFI\refind\`
与
`\EFI\BOOT\BOOTX64.EFI`；旧的 systemd-boot 文件（`\EFI\systemd`、`\EFI\nixos`、`\loader`）与一份链式引导用的
`\EFI\BOOT\refind.conf` 已于 2026-12-03 清理，清理前的完整备份在
`/persistent/var/backups/intel-esp-2026-12-03.tar.gz`。

## 当前方案

- rEFInd 0.14.2 安装在 Intel ESP 的 `\EFI\refind\`，由 NixOS rEFInd 模块随每次 `switch` 重写。
- 主菜单只有 3 个图标，顺序固定：`Windows`、`NixOS`、`Arch (Fanxiang)`；默认进 NixOS，菜单停 2 秒。
- NixOS 图标回车启动最新一代 generation；按 `F2` / `Insert` / `Tab`
  打开子菜单，里面是更旧的 generation（默认保留最近 5 代），可以回滚。最新一代与旧 generation 共用同一内核和 initrd 时，ESP 上只多存一份。
- Windows、Arch 都是手工 stanza：按 ESP 的 PARTUUID 定位卷，直接链式加载对方的 boot loader。
  `scanfor manual` 关闭自动扫描，既不出多余入口，也省掉扫描时间。
- 主题沿用
  `evanpurkhiser/rEFInd-minimal`，选中项下方显示文字；rEFInd 官方图标随包复制到 ESP，主题缺的图标回退到这里。
- NVRAM 里 `rEFInd` 项排在 BootOrder 第一。固件丢失 NVRAM 项时，它自动生成的
  `UEFI: INTEL …, Partition 1` 会走
  `\EFI\BOOT\BOOTX64.EFI`，那里放的也是 rEFInd，同样能进 NixOS。rEFInd 先读自己所在目录的配置，所以
  `\EFI\BOOT\` 里不能再放 `refind.conf`，否则兜底路径会多绕一层loader；它找不到本地配置时回落到
  `\EFI\refind\refind.conf`，相对路径按配置文件所在目录解析。
- NixOS、Arch 与 Windows 一样把硬件 RTC 视为本地时间，避免切换系统后时间偏移。

## 开机耗时

实测（2026-12-03，`systemd-analyze`，最近 7 次启动）：

| 阶段      | 改前                                  | 说明                                                                            |
| --------- | ------------------------------------- | ------------------------------------------------------------------------------- |
| 固件 POST | 15–19 秒                              | MSI B550M，4 根内存。只能在 BIOS 里调，见下                                     |
| rEFInd    | 11.8 秒（不按键）/ 2.5 秒（手动回车） | 原因是菜单超时 10 秒；rEFInd 自身约 1.8 秒                                      |
| 内核      | 0.9 秒                                |                                                                                 |
| initrd    | 4.8 秒                                | SATA 链路 0.8 秒、磁盘探测 1.3 秒、fsck 0.35 秒、挂载 0.6 秒、NixOS 激活 0.7 秒 |
| 用户空间  | 8.2 秒（到 `graphical.target`）       | greetd 在 5.6 秒时就绪；`tailscaled` 等 `network-online` 的 2.5 秒不挡登录界面  |

改后菜单超时 2 秒，rEFInd 阶段约 4 秒。initrd 和用户空间的耗时来自 SATA 根盘的固有延迟，这次没有改。

BIOS 侧（只能手动）：AMD 为缩短内存训练提供了 `Memory Context Restore` 和
`Power Down Enable`，两个都开可以明显缩短POST；`Fast Boot`、关闭 CSM 也可以再省一点。具体菜单名以 BIOS 界面为准。

## NixOS 配置

`flake.nix` 固定主题来源：

```nix
refind-minimal = {
  url = "github:evanpurkhiser/rEFInd-minimal";
  flake = false;
};
```

`hosts/olympians-apollo/default.nix` 启用 rEFInd：

```nix
time.hardwareClockInLocalTime = true;

boot.loader = {
  timeout = 2;
  grub.enable = false;
  systemd-boot.enable = false;
  refind = {
    enable = true;
    maxGenerations = 5;
    # 内联 rEFInd-minimal 的 theme.conf，去掉 hideui 里的 label 以显示选中项文字
    extraConfig = ''
      hideui singleuser,hints,arrows,badges
      icons_dir themes/rEFInd-minimal/icons
      banner themes/rEFInd-minimal/background.png
      banner_scale fillscreen
      selection_big themes/rEFInd-minimal/selection_big.png
      selection_small themes/rEFInd-minimal/selection_small.png
      showtools shutdown
      scanfor manual

      menuentry "Windows" {
        icon /EFI/refind/themes/rEFInd-minimal/icons/os_win.png
        volume 8de23719-2dee-4179-a6c4-033a2f39df32
        loader /EFI/Microsoft/Boot/bootmgfw.efi
      }
    '';
    additionalFiles = refindStockIconFiles // refindMinimalThemeFiles;
  };
  efi = {
    canTouchEfiVariables = true;
    efiSysMountPoint = "/boot";
  };
};
```

- `timeout` 必须写在 `boot.loader.timeout`，模块会把它写进 `refind.conf`；写进 `extraConfig`
  会被模块覆盖。
- `extraConfig` 里 Windows 必须是唯一排在生成项前面的手工 stanza，NixOS 图标才能保持在第二位。
- 主题配置没有 `include` 上游 `theme.conf`，而是内联到 `extraConfig`。上游 `theme.conf` 的 `hideui`
  包含 `label`，会隐藏选中项下方的文字标签；当前内联版本去掉了 `label`，其余选项与上游一致。
- 模块只安装 `refind_x64.efi`，不带 `icons/`。`refindStockIconFiles` 把 `pkgs.refind` 的
  `share/refind/icons/` 复制到
  `/boot/EFI/refind/icons/`，主题缺失的图标自动回退到这里；`os_linux.png` 被替换为
  `os_nixos.png`，NixOS 图标因此显示 NixOS。

### 安装器包装：`hosts/olympians-apollo/refind.nix`

nixpkgs 的 rEFInd 模块把每代 generation 都生成成一级图标，并按菜单位置选默认项，与"主菜单 3 个图标"冲突。
`refind.nix` 用 `lib.mkForce` 接管
`system.build.installBootLoader`，在模块自己的安装器之后做三件事：

1. `refind-postprocess.py` 处理刚生成的 `refind.conf`：最新的 generation 改名为
   `NixOS generation N`，其余 generation 改写成它内部的
   `submenuentry "Generation N-1"`；`default_selection` 从位置序号改成按标题匹配
   `NixOS generation`。解析不到 generation 或 `default_selection`
   时脚本报错退出，ESP 上留着模块刚写的可用配置。
2. 追加 `Arch (Fanxiang)` stanza：`volume` 是梵想 ESP 的 PARTUUID，`loader /EFI/arch/grubx64.efi`。
3. 把 rEFInd 二进制复制到 `\EFI\BOOT\BOOTX64.EFI` 作为兜底，再 `sync -f /boot`。安装器由
   `switch-to-configuration` 以空 `PATH` 运行，`mkdir`、`cp`、`sync`
   必须写成 store 里的绝对路径；写成裸命令时模块已经写完配置才报 `command not found`，`switch`
   以失败中断。

`refind.nix` 里的 `refindInstallConfig` 需与 nixpkgs
`nixos/modules/system/boot/loader/refind/refind.nix` 的同名字段保持一致；上游增删字段时要同步，否则
`switch` 时安装器报 `KeyError`，不会写坏 ESP。

不进 NixOS 的干跑办法：把安装器里的 JSON 复制一份，改 `efiMountPoint`
指向临时目录、`canTouchEfiVariables` 设为 `false`、`nixPath` 指向一个把
`-p /nix/var/nix/profiles/system` 改写到用户可写副本的 `nix-env` 包装，再直接运行安装器与
`refind-postprocess`，检查生成的 `refind.conf`。

把生成的 `efi/` 目录做成 FAT 镜像（`mtools` 的 `mcopy` 即可），用 `qemu-system-x86_64` 加 nixpkgs 的
`OVMF` 启动并截图，能在不重启的情况下检查菜单：OVMF 没有任何 NVRAM 项，走的正是
`\EFI\BOOT\BOOTX64.EFI`
兜底路径。2026-12-03 实测该路径下主题、三个图标和 F2 子菜单（`Generation 96`–`93`）都正常，说明 rEFInd 按配置文件所在目录解析相对路径。

## 固件启动项

| NVRAM 项                                                      | 指向                                          | 来源                                               |
| ------------------------------------------------------------- | --------------------------------------------- | -------------------------------------------------- |
| `rEFInd`                                                      | Intel ESP `\EFI\refind\BOOTX64.EFI`           | NixOS rEFInd 模块，每次 `switch` 重建并排到第一位  |
| `Windows Boot Manager`                                        | ZHITAI ESP `\EFI\Microsoft\Boot\bootmgfw.efi` | Windows                                            |
| `arch`                                                        | 梵想 ESP `\EFI\arch\grubx64.efi`              | Arch 的 `grub-install`                             |
| `UEFI: INTEL …, Partition 1`、`UEFI: Fanxiang …, Partition 1` | 各 ESP 的 `\EFI\BOOT\BOOTX64.EFI`             | MSI 固件自动生成，分别是 rEFInd 与 Arch 的兜底路径 |

模块创建 `rEFInd` 项依赖
`efibootmgr -c`；这块主板的 NVRAM 项曾经丢失过，原因没有复现，所以保留了兜底路径。整理 NVRAM 用模块自带的
`efibootmgr`（`/run/current-system/sw/bin` 里没有），编号以 `efibootmgr -v` 的实际输出为准：

```bash
efibootmgr -v
sudo efibootmgr -b 0002 -B   # 删除指定的 Boot#### 项
sudo efibootmgr -o 0001,0004,0000,0007,0003   # rEFInd、Intel 兜底、Windows、arch、梵想兜底
```

2026-12-03 已删掉悬空的
`Linux Boot Manager`（旧 systemd-boot，所在分区已重装）和两个与固件自动项重复的 `UEFI OS`。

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

配置验证：

```bash
nix eval .#nixosConfigurations.apollo.config.boot.loader.timeout
nix eval .#nixosConfigurations.apollo.config.boot.loader.refind.maxGenerations
nix build .#nixosConfigurations.apollo.config.system.build.toplevel
```

切换后检查 ESP：

```bash
sudo nixos-rebuild switch --flake .#apollo
efibootmgr -v | head
grep -c submenuentry /boot/efi/refind/refind.conf   # 旧 generation 数量
find /boot/efi -maxdepth 2 -iname '*.efi' -printf '%p %s\n'
```

重启后验收：

- rEFInd 主菜单只有 Windows、NixOS、Arch 三个图标，主题与文字标签正常，2 秒后自动进 NixOS。
- NixOS 图标上按 `F2` / `Insert` / `Tab` 能看到旧 generation，选一个能启动。
- Windows、Arch 都能从 rEFInd 启动；BIOS 启动菜单（F11）里 `rEFInd`、`Windows Boot Manager`、`arch`
  以及两个 `UEFI: … Partition 1` 兜底项也都能启动。
- `systemd-analyze` 的 loader 段约 4 秒。

## 回滚方式

- 启动失败：在 rEFInd 的 NixOS 子菜单选旧 generation；或在 BIOS 启动菜单选 Windows、Arch 兜底项。
- 放弃安装器包装：删除 `hosts/olympians-apollo/default.nix` 里的 `./refind.nix` 导入并
  `switch`。菜单会变成每代 generation 一个图标，`maxGenerations` 调回 1 可恢复单图标。
- 换回 systemd-boot：

```nix
boot.loader.systemd-boot.enable = true;
boot.loader.refind.enable = false;
boot.loader.efi.canTouchEfiVariables = true;
boot.loader.efi.efiSysMountPoint = "/boot";
```

然后执行 `sudo nixos-rebuild switch --flake .#apollo`。确认正常后再清理 NVRAM 里的 `rEFInd` 项。

## 参考资料

- NixOS rEFInd options: <https://search.nixos.org/options?channel=unstable&query=refind>
- rEFInd 官方配置文档（`timeout`、`default_selection`、`submenuentry`、`dont_scan_*`）:
  <https://www.rodsbooks.com/refind/configfile.html>
- rEFInd 使用说明（快捷键、减少启动延迟）: <https://www.rodsbooks.com/refind/using.html>
- rEFInd minimal 主题: <https://github.com/evanpurkhiser/rEFInd-minimal>
