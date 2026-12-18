# Limine 浅色菜单与 UEFI 双入口

适用范围为 [Limine v12.11.3][config] 和 nixpkgs `0e38b80e89954d74990f056730ca713b6d95cdd6` 的
[NixOS 默认 Python 安装器][hook]。`enableNg = true` 会切换到另一套安装器。

## 浅色菜单

Limine 逐行绘制文字树，选中时只对标题及两侧空格发出 SGR 7 反显，随后用 SGR
27 恢复。原生菜单没有横向图标栏或逐项图片选项。壁纸可以提供装饰，不能跟随选择移动。[菜单绘制][tree]
· [图形选项][graphics]

Apollo 和 Athena 用 [kbd 2.9.0 的默认字体][kbd]
生成 256 个 8×20 字形。每个 8×16 字形上下各扩两行，保留目录树的竖线。四枚 16×16 图标各占一对闲置的 CP437 线框字形。标题中的字符由
[Flanterm 映射到字形槽位][slots]。字符间距设为零，左右两半才能拼合。两倍缩放后图标为 32×32，行高 40 像素。`interface_resolution`
只作用于引导界面。[字体格式与缩放][font]

`additionalFiles` 将字体写到 ESP 的
`limine/menu.f20`。安装后补充字体的 BLAKE2b 摘要、替换顶层标题并折叠代目录。若需恢复纯文字菜单，移除字体、图标和相应的标题处理，保留目录折叠及 EFI 兜底文件同步，然后重新安装引导器。

下例使用不透明浅底。普通项为深字浅底，选中项为浅字深底。`term_foreground_bright` 和
`term_background_bright` 不控制选中项。[NixOS 选项映射][style] · [Limine 锁定的 Flanterm][pin] ·
[反显处理][sgr] · [前背景交换][swap]

```nix
boot.loader.limine.style = {
  graphicalTerminal = {
    foreground = "243447";
    background = "00F5F6F8";
    palette = "202832;A12636;24663D;805B10;274E88;713A78;285E68;495565";
  };
  interface = {
    brandingColor = "243447";
    helpColor = "495565";
    helpColorBright = "274E88";
  };
};
```

- 背景格式为 `TTRRGGBB`，`00` 完全遮住文字区壁纸，`FF`
  完全透出。显示壁纸时若省略背景，默认叠加半透明黑色
  `80000000`。反显后的字形也会取背景画布像素，壁纸文字区宜保持均匀浅色。需要透出浅色壁纸时可用
  `FFF5F6F8`。[混色][blend] · [默认值][defaults] · [字形绘制][canvas]
- 条目说明用 ANSI 36，取普通调色板第七色。倒计时正文和数字分别用 `helpColor` 和
  `helpColorBright`，即使隐藏操作提示也应设深色。[调色板顺序][palette] · [说明文字][comment] ·
  [倒计时][timer]

## 目录与倒计时

`/NixOS generations` 后接 `//Generation …` 构成默认折叠的目录，`/+NixOS generations`
默认展开。Enter 切换目录状态。默认选中目录会跳过倒计时，所以要自动启动，应让默认项指向可启动条目。[目录语法][dirs]
· [按键处理][enter] · [默认项][default] · [倒计时条件][timer]

NixOS 生成 `default_entry: 1`，`boot.loader.timeout = 2`
对应两秒。安装目标单独排第一，随后是默认展开的代目录和各 profile 目录，最后追加
`extraEntries`。`boot.loader.limine.maxGenerations`
按 profile 分别截取最新若干代，设为 5 或 3 时，顶部快捷项另计。若要折叠代目录，只去掉对应目录的
`+`，保留顶部快捷项。[全局配置][style] · [代数截取][gens] · [菜单生成顺序][generate]

## 跨盘启动

Windows 示例中的 GUID 来自上游语法示例，实际需换成目标 EFI 系统分区（ESP）的 GPT
**PARTUUID**。Arch 同理，路径指向其 ESP 上实际安装的 EFI 程序。`boot():/`
指配置所在分区，`guid(…):/`
按 GUID 查找卷，无需依赖磁盘枚举顺序。GPT 分区 GUID 与受支持的文件系统 UUID 共用查找空间。[EFI 链式启动][efi]
· [路径语法][guid] · [卷查找][lookup]

```text
/Windows
    protocol: efi
    path: guid(736b5698-5ae1-4dff-be2c-ef8f44a61c52):/EFI/Microsoft/Boot/bootmgfw.efi
```

## NVRAM 与兜底入口

- x86-64 下，`efiInstallAsRemovable = false` 安装到 `EFI/limine/BOOTX64.EFI`，且仅在
  `boot.loader.efi.canTouchEfiVariables = true` 时注册 NVRAM。安装器按标签前缀 `Limine`
  搜索并替换首个匹配项，多盘同名时需注意。`efiInstallAsRemovable = true` 改装到
  `EFI/BOOT/BOOTX64.EFI` 并跳过注册。一次安装只选一个目标。[选项默认值][removable] ·
  [目标路径][target] · [注册与替换][nvram]
- 要同时维护两条路径，可在普通安装完成后通过 `extraInstallCommands`
  同步最终 EFI 文件到兜底路径。该路径在同一 ESP 上由各系统共用，覆盖前需确认原文件归属。启用
  `enrollConfig`
  时，安装器先将配置摘要写入 EFI，再处理签名。若安装后改目录标题，须同步更新摘要及适用的签名，再复制最终文件。[执行顺序][hook]
  · [摘要和签名][enroll]
- 两个入口可共用 ESP 上的 `limine/limine.conf`。Limine 优先读取 EFI 程序同目录的配置，再依次找
  `/boot/limine/limine.conf`、`/boot/limine.conf`、`/limine/limine.conf` 和
  `/limine.conf`。旧的同目录配置可能让两个入口显示不同菜单。[安装目录][location] ·
  [配置写入][generate] · [搜索顺序][search]
- UEFI 定义了 x64 默认文件名
  `BOOTX64.EFI`。固件按设备启动且未指定文件时，固定盘也适用默认文件搜索。若仅丢失 Limine 启动项，其他有效启动项仍可能先成功，固件未必进入恢复流程或选中目标盘。兜底路径提供从该盘启动的机会，无法保证固件自动优先进入 Limine。[UEFI 2.11 启动管理器](https://uefi.org/specs/UEFI/2.11/03_Boot_Manager.html#boot-manager-programming)
  · [恢复顺序](https://uefi.org/specs/UEFI/2.11/03_Boot_Manager.html#boot-option-recovery) ·
  [默认文件名](https://uefi.org/specs/UEFI/2.11/03_Boot_Manager.html#removable-media-boot-behavior)

[config]: https://github.com/limine-bootloader/limine/blob/v12.11.3/CONFIG.md
[tree]: https://github.com/limine-bootloader/limine/blob/v12.11.3/common/menu.c#L1365-L1455
[graphics]: https://github.com/limine-bootloader/limine/blob/v12.11.3/CONFIG.md#L132-L255
[font]: https://github.com/limine-bootloader/limine/blob/v12.11.3/CONFIG.md#L210-L236
[kbd]: https://github.com/legionus/kbd/blob/v2.9.0/data/consolefonts/default8x16.psfu
[slots]:
  https://github.com/Mintsuki/Flanterm/blob/3e311fe2ce4f663273c22d1a229745bc53afa930/src/flanterm.c#L1639-L1678
[pin]: https://github.com/limine-bootloader/limine/blob/v12.11.3/bootstrap#L77-L80
[sgr]:
  https://github.com/Mintsuki/Flanterm/blob/3e311fe2ce4f663273c22d1a229745bc53afa930/src/flanterm.c#L361-L375
[swap]:
  https://github.com/Mintsuki/Flanterm/blob/3e311fe2ce4f663273c22d1a229745bc53afa930/src/flanterm_backends/fb.c#L563-L571
[canvas]:
  https://github.com/Mintsuki/Flanterm/blob/3e311fe2ce4f663273c22d1a229745bc53afa930/src/flanterm_backends/fb.c#L613-L625
[blend]: https://github.com/limine-bootloader/limine/blob/v12.11.3/common/lib/gterm.c#L302-L313
[defaults]: https://github.com/limine-bootloader/limine/blob/v12.11.3/common/lib/gterm.c#L642-L649
[palette]: https://github.com/limine-bootloader/limine/blob/v12.11.3/CONFIG.md#L238-L250
[comment]: https://github.com/limine-bootloader/limine/blob/v12.11.3/common/menu.c#L1670-L1676
[timer]: https://github.com/limine-bootloader/limine/blob/v12.11.3/common/menu.c#L2225-L2243
[dirs]: https://github.com/limine-bootloader/limine/blob/v12.11.3/CONFIG.md#L43-L65
[enter]: https://github.com/limine-bootloader/limine/blob/v12.11.3/common/menu.c#L2410-L2422
[default]: https://github.com/limine-bootloader/limine/blob/v12.11.3/CONFIG.md#L114-L131
[efi]: https://github.com/limine-bootloader/limine/blob/v12.11.3/CONFIG.md#L350-L360
[guid]: https://github.com/limine-bootloader/limine/blob/v12.11.3/CONFIG.md#L397-L420
[lookup]: https://github.com/limine-bootloader/limine/blob/v12.11.3/common/lib/uri.c#L192-L219
[search]: https://github.com/limine-bootloader/limine/blob/v12.11.3/CONFIG.md#L3-L25
[style]:
  https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/nixos/modules/system/boot/loader/limine/limine.nix#L15-L43
[hook]:
  https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/nixos/modules/system/boot/loader/limine/limine.nix#L572-L596
[removable]:
  https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/nixos/modules/system/boot/loader/limine/limine.nix#L226-L233
[gens]:
  https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/nixos/modules/system/boot/loader/limine/limine-install.py#L87-L105
[generate]:
  https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/nixos/modules/system/boot/loader/limine/limine-install.py#L571-L629
[target]:
  https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/nixos/modules/system/boot/loader/limine/limine-install.py#L639-L667
[nvram]:
  https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/nixos/modules/system/boot/loader/limine/limine-install.py#L738-L824
[enroll]:
  https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/nixos/modules/system/boot/loader/limine/limine-install.py#L669-L735
[location]:
  https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/nixos/modules/system/boot/loader/limine/limine-install.py#L516-L518
