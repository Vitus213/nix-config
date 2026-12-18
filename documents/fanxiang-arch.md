# 梵想盘 Arch 玩具系统

`apollo` 的梵想 S500Pro 256GB 上装了一套 Arch
Linux，用来折腾，不承担生产数据。它不归 nix-config 管理，本文只记录装了什么、怎么装、怎么启动。

## 布局

| 分区                                                                              | 内容                                                        |
| --------------------------------------------------------------------------------- | ----------------------------------------------------------- |
| 第 1 分区 ESP 1G，PARTUUID `d622b8d9-1955-4025-b242-c9147a7fa67d`，卷标 `ARCHESP` | GRUB：`\EFI\arch\grubx64.efi`，兜底 `\EFI\BOOT\BOOTX64.EFI` |
| 第 2 分区 ext4 237G，卷标 `arch-root`                                             | 根分区；没有独立 swap，用 `zram-generator`                  |

主机名 `dionysus`，用户 `vitus`（`wheel` 组）。

## 装了什么

- 内核 `linux` 加备用 `linux-lts`，CPU 微码 `amd-ucode`；NVIDIA 开源内核模块 `nvidia-open` /
  `nvidia-open-lts`（Arch 仓库现在只有开源模块，RTX 3070 可用；`lib32-nvidia-utils`
  给 Steam 用）。initramfs 带 NVIDIA 模块做早期 KMS， `nvidia_drm modeset=1 fbdev=1`。
- KDE
  Plasma（Wayland 会话）加 SDDM 自动登录；`konsole`、`dolphin`、`ark`、`gwenview`、`kate`、`spectacle`、
  `okular`、`firefox`、Steam（启用 `multilib`）。
- NetworkManager（关闭
  `NetworkManager-wait-online`，避免拖慢开机）、bluez、systemd-timesyncd、fstrim；fcitx5 中文输入；Noto
  CJK 字体。
- `base-devel`、git、neovim、kitty、zsh、fastfetch、btop。
- 时区 `Asia/Shanghai`，`LANG=zh_CN.UTF-8`，RTC 按本地时间保存，与 Windows、NixOS 一致。
- 镜像列表：清华、中科大、上海交大。清华和中科大同步最新，上海交大在 2026-12-03 实测落后一代。

## 安装

`scripts/install-fanxiang-arch.sh` 从正在运行的 NixOS 直接写入梵想盘。NVMe 编号可能对调，执行前用
`lsblk -o PATH,MODEL,PARTUUID` 核对脚本的 `DISK`
指向 S500Pro。保留脚本的型号检查。在仓库根目录执行：

```bash
nix shell nixpkgs#pacman nixpkgs#arch-install-scripts nixpkgs#dosfstools nixpkgs#e2fsprogs \
  -c sudo env TOOLS_PATH="$PATH" "$PWD/scripts/install-fanxiang-arch.sh"
```

`pacman -Sw` 在 nixpkgs 版里也要 root，想提前拉包就用 `pacman -Sp` 打印地址再交给 `curl -fL -O`
下载到任意可写目录（不带 `-f` 会把镜像的 403 页面存成包文件），安装时用
`ARCH_PACMAN_CACHE=/那个目录` 指过去，脚本会直接复用缓存。

脚本会清空 ESP 与根分区，保留 GPT 分区表。Limine 按 ESP 的 PARTUUID 找到 GRUB。

1. 校验盘型号、分区容量、无挂载，然后 `wipefs`、`blkdiscard`、重新 `mkfs`。
2. nixpkgs 的 `pacman --root` 只装 `pacman` 和 `systemd`（`SigLevel` 暂时为
   `Never`）。它会执行新根分区自带的 Arch 钩子，但这台机器上这些钩子命令在宿主 pacman 下全部段错误，原因没有定位；这一步的钩子失败被容忍，只校验两个包是否装上。
3. 其余软件交给新系统自己的 pacman：在 chroot 里 `pacman -Sy --needed`
   整份包列表，缓存目录绑定挂载进去， `DownloadUser = root` 绕开尚未创建的 `alpm` 用户，先
   `update-ca-trust`
   重建证书包（第一阶段这个钩子没跑成，缺它 chroot 里走不了 TLS）。钩子（sysusers、ldconfig、depmod、mkinitcpio、字体与图标缓存等）在 chroot 里正常执行。随后进
   `arch-chroot`：`pacman-key --init` / `--populate archlinux`， `pacman -Syy`
   恢复签名校验，再补跑一遍 `systemd-sysusers`、`systemd-tmpfiles --create`、`ldconfig`、
   `update-ca-trust`。
4. GRUB 装两次：正式的 `\EFI\arch\grubx64.efi` 加 NVRAM 项 `arch`（`--bootloader-id`
   就是标签名），以及 `--removable --no-nvram` 的 `\EFI\BOOT\BOOTX64.EFI`。
5. 用户密码是随机临时密码，写在 NixOS 的 `/root/fanxiang-arch-password.txt`，首次登录后用 `passwd`
   更换。

## 启动

[Limine](./limine-boot.md) 的 `Arch (Fanxiang)` 项链式加载梵想 ESP 上的 GRUB。BIOS 启动菜单里另有
`arch` 和固件自动生成的 `UEFI: Fanxiang …, Partition 1` 两个入口。GRUB 菜单停 2 秒；`GRUB_DEFAULT`
指定为 `linux`，`linux-lts` 在 Advanced options 里备用（内核文件名不带版本号，`grub-mkconfig` 默认把
`linux-lts` 排在前面）。`os-prober` 关闭，GRUB 不扫描别的盘。

## 日常维护

- 更新用 `sudo pacman -Syu`；AUR 包用 `base-devel` 加 `git` 手动 `makepkg -si`。
- `linux` 升级后 `nvidia-open` 偶尔还没跟上，这时 NVIDIA 模块加载失败，重启时选 `linux-lts`。
- 重装或更新 Arch 时保持 ESP 的 PARTUUID 不变，并用 `grub-install --bootloader-id=arch` 保持
  `\EFI\arch\grubx64.efi` 路径不变。

## 清掉 Arch

只删除 `hosts/olympians-apollo/default.nix` 的 `boot.loader.limine.extraEntries` 中的
`/Arch (Fanxiang)` 段，保留 Windows，执行 `switch`，再执行 `sudo efibootmgr -b <arch 的编号> -B`
删除 NVRAM 项；分区按需重新格式化。
