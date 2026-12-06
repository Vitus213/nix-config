# rEFInd 引导方案

本文记录 `apollo` 与 `athena`
的引导链：rEFInd 装在各自的 ESP 上，管理 NixOS 本身的多代 generation，并链式启动 Windows；公共部分是同一个模块
`hosts/_shared/refind.nix`。`apollo`
另有梵想盘上的 Arch，它的来历见[梵想盘 Arch 玩具系统](./fanxiang-arch.md)。

## 实机布局

### apollo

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

### athena

| 磁盘                                   | 分区                                                                                                            | 内容                                             | 引导文件                                                                                                 |
| -------------------------------------- | --------------------------------------------------------------------------------------------------------------- | ------------------------------------------------ | -------------------------------------------------------------------------------------------------------- |
| `Fanxiang S790C 2TB`（`/dev/nvme0n1`） | `nvme0n1p1` ESP，FAT32，300M，UUID `E394-2F85`，PARTUUID `5c42c1e7-9083-4bcb-9c93-1afc574f0744`，挂载到 `/boot` | rEFInd、内核、initrd、主题、Windows Boot Manager | `\EFI\refind\BOOTX64.EFI`（主入口），`\EFI\BOOT\BOOTX64.EFI`（兜底），`\EFI\Microsoft\Boot\bootmgfw.efi` |
| 同上                                   | `nvme0n1p3` NTFS                                                                                                | Windows                                          | —                                                                                                        |
| 同上                                   | `nvme0n1p5` ext4，UUID `fdba9ad4-…`                                                                             | NixOS 根分区                                     | —                                                                                                        |

NixOS 与 Windows 共用这一个 ESP，Windows stanza 的 `volume` 就是它的 PARTUUID。Secure
Boot 关闭。ESP 只有 300M，旧 systemd-boot 文件已在 rEFInd 重启成功后清理，余量见
[athena 的 ESP 空间](#athena-的-esp-空间)。

## 当前方案

- rEFInd 0.14.2 安装在各自 ESP 的 `\EFI\refind\`，由 `hosts/_shared/refind.nix` 随每次 `switch`
  重写。
- 主菜单图标顺序固定，默认进 NixOS，菜单停 2 秒：`apollo` 是 `Windows`、`NixOS`、`Arch (Fanxiang)`
  三个，`athena` 是 `Windows`、`NixOS` 两个。
- NixOS 图标回车启动最新一代 generation；按 `F2` / `Insert` / `Tab`
  打开子菜单，里面是更旧的 generation（`apollo` 保留最近 5 代，`athena`
  3 代），可以回滚。最新一代与旧 generation 共用同一内核和 initrd 时，ESP 上只多存一份。
- Windows、Arch 都是手工 stanza：按 ESP 的 PARTUUID 定位卷，直接链式加载对方的 boot loader。
  `scanfor manual` 关闭自动扫描，既不出多余入口，也省掉扫描时间。
- 主题沿用
  `evanpurkhiser/rEFInd-minimal`，选中项下方显示文字；rEFInd 官方图标随包复制到 ESP，主题缺的图标回退到这里。
- NVRAM 里 `rEFInd` 项排在 BootOrder 第一。固件丢失 NVRAM 项时，固件兜底路径 `\EFI\BOOT\BOOTX64.EFI`
  仍进同一个菜单：该目录的 `refind.conf` 用 `timeout -1` 立即链式加载
  `\EFI\refind\BOOTX64.EFI`，主题、图标和 2 秒超时都由正式目录的配置提供。rEFInd
  0.14.2 只读取自身目录的 `refind.conf`，兜底目录里没有配置时只会显示内置的文本菜单。
- 两台主机的 NixOS 与 Windows（`apollo`
  另有 Arch）一样把硬件 RTC 视为本地时间，避免切换系统后时间偏移。

## 开机耗时

`apollo` 实测（2026-12-03，`systemd-analyze`，最近 7 次启动）：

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

`hosts/_shared/refind.nix` 对导入它的主机启用 rEFInd，并关闭 grub 与 systemd-boot；主题行以
`lib.mkBefore` 写进 `boot.loader.refind.extraConfig`，官方图标与主题文件写进
`additionalFiles`，主机只在 `default.nix` 里写各自的差异。`hosts/olympians-athena/default.nix`：

```nix
time.hardwareClockInLocalTime = true;

boot.loader = {
  # 菜单只停 2 秒，默认进 NixOS
  timeout = 2;
  refind = {
    # 与 Windows 共用的 ESP 只有 300M：主菜单只留 1 个 NixOS 图标，最近 3 代之外的
    # generation 不写入，内核、initrd 才不会写满
    maxGenerations = 3;
    # volume 是本机 ESP（/dev/nvme0n1p1）的 PARTUUID，与 rEFInd 同一个分区
    extraConfig = ''
      menuentry "Windows" {
        icon /EFI/refind/themes/rEFInd-minimal/icons/os_win.png
        volume 5c42c1e7-9083-4bcb-9c93-1afc574f0744
        loader /EFI/Microsoft/Boot/bootmgfw.efi
      }
    '';
  };
  efi = {
    canTouchEfiVariables = true;
    efiSysMountPoint = "/boot";
  };
};
```

`hosts/olympians-apollo/default.nix` 结构相同：`maxGenerations = 5`，Windows stanza 的 `volume`
换成 ZHITAI ESP 的 PARTUUID，另有一条排在所有生成项之后的 Arch 入口：

```nix
modules.boot.refind.extraEntries = ''
  menuentry "Arch (Fanxiang)" {
    icon /EFI/refind/themes/rEFInd-minimal/icons/os_arch.png
    volume d622b8d9-1955-4025-b242-c9147a7fa67d
    loader /EFI/arch/grubx64.efi
  }
'';
```

- `timeout` 必须写在 `boot.loader.timeout`，模块会把它写进 `refind.conf`；写进 `extraConfig`
  会被模块覆盖。
- 主机的手工 stanza 写在
  `boot.loader.refind.extraConfig`，自动排在共享模块的主题行之后、生成项之前。Windows 必须是这里唯一的手工 stanza，NixOS 图标才能保持在第二位；要排到生成项之后的外部系统（`apollo`
  的Arch）写 `modules.boot.refind.extraEntries`。
- 主题配置没有 `include` 上游 `theme.conf`，而是内联到 `extraConfig`。上游 `theme.conf` 的 `hideui`
  包含 `label`，会隐藏选中项下方的文字标签；当前内联版本去掉了 `label`，其余选项与上游一致。
- 模块只安装 `refind_x64.efi`，不带 `icons/`。共享模块把 `pkgs.refind` 的 `share/refind/icons/`
  复制到 `/boot/EFI/refind/icons/`，主题缺失的图标自动回退到这里；`os_linux.png` 被替换为
  `os_nixos.png`，NixOS 图标因此显示 NixOS。

### 安装器包装：`hosts/_shared/refind.nix`

nixpkgs 的 rEFInd 模块把每代 generation 都生成成一级图标，并按菜单位置选默认项，与"主菜单只留固定图标"冲突。
`hosts/_shared/refind.nix` 用 `lib.mkForce` 接管
`system.build.installBootLoader`，在模块自己的安装器之后做三件事：

1. `refind-postprocess.py` 处理刚生成的 `refind.conf`：最新的 generation 改名为
   `NixOS generation N`，其余 generation 改写成它内部的
   `submenuentry "Generation N-1"`；`default_selection` 从位置序号改成按标题匹配
   `NixOS generation`。解析不到 generation 或 `default_selection`
   时脚本报错退出，ESP 上留着模块刚写的可用配置。
2. 追加主机 `modules.boot.refind.extraEntries` 里的 stanza。`apollo` 是 `Arch (Fanxiang)`：`volume`
   是梵想 ESP 的 PARTUUID，`loader /EFI/arch/grubx64.efi`；`athena` 为空，不追加。
3. 把 rEFInd 二进制复制到 `\EFI\BOOT\BOOTX64.EFI`，并在同目录放一份立即链式加载
   `\EFI\refind\BOOTX64.EFI` 的 `refind.conf` 作为兜底，再 `sync -f /boot`。安装器由
   `switch-to-configuration` 以空 `PATH` 运行，`mkdir`、`cp`、`sync`
   必须写成 store 里的绝对路径；写成裸命令时模块已经写完配置才报 `command not found`，`switch`
   以失败中断。

共享模块里的 `refindInstallConfig` 需与 nixpkgs `nixos/modules/system/boot/loader/refind/refind.nix`
的同名字段保持一致；上游增删字段时要同步，否则 `switch` 时安装器报 `KeyError`，不会写坏 ESP。

不进 NixOS 的干跑办法：把安装器里的 JSON 复制一份，改 `efiMountPoint`
指向临时目录、`canTouchEfiVariables` 设为 `false`、`nixPath` 指向一个把
`-p /nix/var/nix/profiles/system` 改写到用户可写副本的 `nix-env` 包装，再直接运行安装器与
`refind-postprocess`，检查生成的 `refind.conf`。以 root 运行时不需要 `nixPath`
包装，安装器可以直接读 system profile。

把生成的 `efi/` 目录做成 FAT 镜像（`mtools` 的 `mcopy` 即可），用 `qemu-system-x86_64` 加 nixpkgs 的
`OVMF` 启动并截图，能在不重启的情况下检查菜单。OVMF 没有任何 NVRAM 项，走的正是
`\EFI\BOOT\BOOTX64.EFI` 兜底路径，所以镜像的根目录必须直接是
`EFI/`。2026-12-04 用 athena 的配置实测：不按键时经兜底配置直接进正式菜单，主题、Windows 与 NixOS 两个图标和 F2 子菜单（`Generation 28`、`27`）正常；Windows
stanza 按 ESP 的 PARTUUID 找到同一 ESP 上的 `\EFI\Microsoft\Boot\bootmgfw.efi`
并启动。同日删掉兜底配置再测，兜底路径只剩内置文本菜单，第一项是 Windows，20 秒后自动进 Windows。rEFInd
0.14.2 的 `refind/config.c` 只在自身目录找 `refind.conf`，与两次实测一致。

## 固件启动项

### apollo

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

### athena

| NVRAM 项               | 编号（2026-12-05） | 指向                                   | 来源                              |
| ---------------------- | ------------------ | -------------------------------------- | --------------------------------- |
| `rEFInd`               | `Boot0004`         | ESP `\EFI\refind\BOOTX64.EFI`          | NixOS rEFInd 模块，BootOrder 第一 |
| `Windows Boot Manager` | `Boot0000`         | ESP `\EFI\Microsoft\Boot\bootmgfw.efi` | Windows                           |

重启后实机 `BootCurrent: 0004`，已通过 rEFInd 进入 generation
30（`3cvrnz03…`）。2026-12-05 删除旧 systemd-boot 的 `Boot0003` 后，BootOrder 为
`0004,0000`；此前设备路径为空的 `Boot0001`、 `Boot0002` 在本次检查时已经不存在。

内核为 `6.18.63`，NVIDIA 驱动为 `595.112.07`，`nvidia-container-toolkit-cdi-generator.service` 为
`active`、`Result=success`，系统失败单元为 0。`systemd-analyze`
显示引导器 2.400 秒，启动总耗时 22.782 秒。该检查确认实际启动链和运行状态；没有通过实机屏幕确认菜单外观，也未进入 Windows 验收。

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

配置验证（`<host>` 换成 `apollo` 或 `athena`）：

```bash
nix eval .#nixosConfigurations.<host>.config.boot.loader.timeout
nix eval .#nixosConfigurations.<host>.config.boot.loader.refind.maxGenerations
nix build .#nixosConfigurations.<host>.config.system.build.toplevel
```

切换后检查 ESP：

```bash
sudo nixos-rebuild switch --flake .#<host>
efibootmgr -v | head
grep -c submenuentry /boot/efi/refind/refind.conf   # 旧 generation 数量
find /boot/efi -maxdepth 2 -iname '*.efi' -printf '%p %s\n'
```

重启后验收：

- rEFInd 主菜单只有 Windows、NixOS（`apollo`
  另有 Arch）几个图标，主题与文字标签正常，2 秒后自动进 NixOS。
- NixOS 图标上按 `F2` / `Insert` / `Tab` 能看到旧 generation，选一个能启动。
- Windows（`apollo` 另有 Arch）都能从 rEFInd 启动；BIOS 启动菜单（F11）里
  `rEFInd`、`Windows Boot Manager` 以及 `UEFI: … Partition 1` 兜底项也都能启动。
- `apollo` 的 `systemd-analyze` loader 段约 4 秒。

## 回滚方式

- 启动失败：在 rEFInd 的 NixOS 子菜单选旧 generation；或在 BIOS 启动菜单选择 Windows、Arch 入口。athena 的旧 systemd-boot 已删除；恢复旧引导文件需要下方记录的 ESP 备份或安装介质。
- 放弃安装器包装：去掉 `hosts/_shared/refind.nix` 里 `system.build.installBootLoader` 那段并
  `switch`。菜单会变成每代 generation 一个图标，把主机的 `maxGenerations` 调回 1 可恢复单图标。
- 换回 systemd-boot：删除主机 `default.nix` 里的 `../_shared/refind.nix`
  导入、`boot.loader.refind`、 `boot.loader.timeout` 与 `modules.boot.refind.extraEntries`，改成：

```nix
boot.loader.systemd-boot = {
  enable = true;
  configurationLimit = 3; # athena；apollo 用仓库默认的 10
};
boot.loader.efi.canTouchEfiVariables = true;
boot.loader.efi.efiSysMountPoint = "/boot";
```

然后执行 `sudo nixos-rebuild switch --flake .#<host>`。确认正常后再清理 NVRAM 里的 `rEFInd` 项。

## athena 的 ESP 空间

athena 的 ESP（300M）与 Windows 共用，切换到 rEFInd 前余量 156M。切换后 ESP 上各部分的占用：

| 内容                                                                           | 大小                                |
| ------------------------------------------------------------------------------ | ----------------------------------- |
| 最近 3 代 generation 的内核与 initrd（`\EFI\refind\kernels\`、`\EFI\refind\`） | 约 113M，同一内核或 initrd 只存一份 |
| rEFInd 二进制、主题、官方图标（`\EFI\refind\`、`\EFI\BOOT\BOOTX64.EFI`）       | 约 3M                               |
| Windows 自己的文件（`\EFI\Microsoft\`）                                        | 32M                                 |

旧 systemd-boot 文件 `\EFI\nixos\`、`\EFI\systemd\`、`\loader\`
已于 2026-12-05 清理。清理后 ESP 已用 146M、可用 155M（49%）；本次清理前可用 44M。

清理前后 rEFInd 主程序与配置、兜底程序与配置，以及 Windows 的 `bootmgfw.efi`
SHA256 一致；菜单引用的所有内核与 initrd 文件均存在。Windows 的 `\EFI\Microsoft\` 保留。

完整 ESP 备份保留两份：

- 切换 rEFInd 前：`/var/backups/athena-esp-2026-12-04.tar.gz`。
- 清理旧引导前：`/var/backups/athena-esp-before-cleanup-20261205-034721.tar.gz`。

可以继续正常 rebuild。`maxGenerations = 3`
限制菜单代数，同一内核与 initrd 会复用文件；若三代分别使用不同的内核与 initrd，占用仍会增加。内核升级或调高保留代数前应检查
`df -h /boot`，确保能容纳新内核与 initrd。

## 参考资料

- NixOS rEFInd options: <https://search.nixos.org/options?channel=unstable&query=refind>
- rEFInd 官方配置文档（`timeout`、`default_selection`、`submenuentry`、`dont_scan_*`）:
  <https://www.rodsbooks.com/refind/configfile.html>
- rEFInd 使用说明（快捷键、减少启动延迟）: <https://www.rodsbooks.com/refind/using.html>
- rEFInd minimal 主题: <https://github.com/evanpurkhiser/rEFInd-minimal>
