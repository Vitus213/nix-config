#!/usr/bin/env bash
# 把 Arch Linux 装进 apollo 的梵想 S500Pro（/dev/nvme0n1），从正在运行的 NixOS 直接执行，不用重启。
#
# 整盘数据会被清空：ESP 和根分区都重新格式化，GPT 分区表保持不变，rEFInd 靠 ESP 的 PARTUUID
# 链式启动这里的 \EFI\arch\grubx64.efi。
#
# 工具来自 nixpkgs，由调用方通过 TOOLS_PATH 传入，例如在仓库根目录：
#   nix shell nixpkgs#pacman nixpkgs#arch-install-scripts nixpkgs#dosfstools nixpkgs#e2fsprogs \
#     -c sudo env TOOLS_PATH="$PATH" "$PWD/scripts/install-fanxiang-arch.sh"
set -euo pipefail
umask 022
export PATH="${TOOLS_PATH:?需要通过 TOOLS_PATH 提供 nixpkgs 的 pacman、arch-chroot 等工具}:$PATH"

DISK=/dev/nvme0n1
ESP=${DISK}p1
ROOT=${DISK}p2
MNT=/mnt/fanxiang-arch
HOSTNAME=dionysus
USER_NAME=vitus
MIRROR=https://mirrors.tuna.tsinghua.edu.cn/archlinux
# 可用 pacman -Sp 列出地址、curl -fL -O 预下载到用户可写目录，再通过 ARCH_PACMAN_CACHE 指过来，省掉安装时的等待
CACHE=${ARCH_PACMAN_CACHE:-/var/cache/pacman/fanxiang}
WORK=$(mktemp -d /tmp/fanxiang-arch.XXXXXX)
trap 'umount -R "$MNT" 2>/dev/null || true; rm -rf "$WORK"' EXIT

[[ $EUID -eq 0 ]] || { echo "需要 root" >&2; exit 1; }
grep -q 'Fanxiang S500Pro' <(lsblk -dn -o MODEL "$DISK") || { echo "$DISK 不是梵想盘" >&2; exit 1; }
for part in "$ESP" "$ROOT"; do
  [[ -b $part ]] || { echo "缺少分区 $part" >&2; exit 1; }
  [[ -z $(findmnt -rn -S "$part") ]] || { echo "$part 仍有挂载" >&2; exit 1; }
done
[[ $(blockdev --getsize64 "$ROOT") -gt $((200 * 1024 ** 3)) ]] || { echo "根分区容量异常" >&2; exit 1; }
for tool in pacman arch-chroot genfstab mkfs.vfat mkfs.ext4 wipefs; do
  command -v "$tool" >/dev/null || { echo "缺少工具 $tool" >&2; exit 1; }
done

echo "==> 格式化 $ESP / $ROOT"
wipefs -a "$ESP" "$ROOT"
blkdiscard "$ROOT" 2>/dev/null || true
mkfs.vfat -F 32 -n ARCHESP "$ESP"
mkfs.ext4 -F -L arch-root "$ROOT"
mkdir -p "$MNT"
mount "$ROOT" "$MNT"
mkdir -p "$MNT/boot"
mount "$ESP" "$MNT/boot"
# 新文件系统上只有 lost+found，pacman 和 arch-chroot 需要的基础目录要先建好，模式照抄 pacstrap
mkdir -p "$MNT"/{etc,var/lib/pacman,var/cache/pacman/pkg,var/log}
mkdir -p "$MNT"/{run,dev,sys,proc} && chmod 0555 "$MNT"/{run,dev,sys,proc}
mkdir -p "$MNT/tmp" && chmod 1777 "$MNT/tmp"
cp -L /etc/resolv.conf "$MNT/etc/resolv.conf"
# 与 pacstrap 相同：挂上 api 文件系统，后面 chroot 里执行的 pacman 钩子（sysusers、mkinitcpio 等）才正常
mount --bind /proc "$MNT/proc"
mount --bind /sys "$MNT/sys"
mount --bind /dev "$MNT/dev"
mount --bind /dev/pts "$MNT/dev/pts"
mount --bind /dev/shm "$MNT/dev/shm"

# 首次安装没有 keyring， SigLevel 先关掉；进 chroot 后初始化 keyring 再恢复校验。
cat >"$WORK/pacman.conf" <<EOF
[options]
Architecture = x86_64
SigLevel = Never
HoldPkg = pacman glibc
CacheDir = $CACHE/
Color
ParallelDownloads = 8

[core]
Server = $MIRROR/\$repo/os/\$arch
[extra]
Server = $MIRROR/\$repo/os/\$arch
[multilib]
Server = $MIRROR/\$repo/os/\$arch
EOF
mkdir -p "$CACHE"

packages=(
  base base-devel
  linux linux-lts linux-firmware amd-ucode
  nvidia-open nvidia-open-lts nvidia-utils lib32-nvidia-utils nvidia-settings
  grub efibootmgr mtools dosfstools
  networkmanager bluez bluez-utils
  plasma sddm xorg-xwayland konsole dolphin ark gwenview kate spectacle okular firefox
  steam
  fcitx5-im fcitx5-chinese-addons fcitx5-configtool noto-fonts-cjk noto-fonts-emoji ttf-dejavu
  zram-generator openssh git vim neovim fastfetch btop kitty zsh
)
# 宿主的 nixpkgs pacman 在这个 chroot 里执行 Arch 钩子时段错误（原因未定位），
# 所以它只负责装 pacman 和 systemd（钩子失败无所谓），其余包交给新系统自己的 pacman 在 chroot 里装
echo "==> 安装 pacman 与 systemd"
pacman --config "$WORK/pacman.conf" --root "$MNT" --cachedir "$CACHE" --noconfirm -Sy pacman systemd
for pkg in pacman systemd; do
  pacman --config "$WORK/pacman.conf" --root "$MNT" -Qi "$pkg" >/dev/null || { echo "基础包 $pkg 没有装上" >&2; exit 1; }
done
# systemd 包自带的 resolv.conf 软链被存成 .pacnew（指向 chroot 里不存在的 systemd-resolved），删掉它，
# 保留普通文件交给 NetworkManager
rm -f "$MNT/etc/resolv.conf.pacnew"
cp -L /etc/resolv.conf "$MNT/etc/resolv.conf"

echo "==> 用 Arch 自带的 pacman 安装其余软件（约 3.3GB），钩子在 chroot 里正常执行"
# DownloadUser = root：pacman 默认以 alpm 用户下载，该用户要靠钩子创建，这时还没跑过
sed -e 's#^CacheDir = .*#CacheDir = /var/cache/pacman/pkg/#' -e '/^SigLevel = Never/a DownloadUser = root' "$WORK/pacman.conf" >"$MNT/tmp/bootstrap-pacman.conf"
mount --bind "$CACHE" "$MNT/var/cache/pacman/pkg"
# update-ca-trust 钩子在第一阶段没跑成，先重建证书包，chroot 里才能走 TLS
chroot "$MNT" /bin/sh -c "export PATH=/usr/local/sbin:/usr/local/bin:/usr/bin; update-ca-trust; pacman --config /tmp/bootstrap-pacman.conf --noconfirm -Sy --needed ${packages[*]}" ||
  echo "警告：安装事务返回非零（通常是钩子失败），继续" >&2
# 钩子失败不算致命，基础包缺失才是
for pkg in bash systemd linux linux-lts grub mkinitcpio nvidia-open plasma-desktop sddm networkmanager; do
  chroot "$MNT" /usr/bin/pacman -Q "$pkg" >/dev/null || { echo "基础包 $pkg 没有装上" >&2; exit 1; }
done
umount "$MNT/var/cache/pacman/pkg"
rm -f "$MNT/tmp/bootstrap-pacman.conf"

genfstab -U "$MNT" >"$MNT/etc/fstab"
# 每一段都读完输入；若让 head 提前关闭管道，pipefail 会让这一行以 141 失败并中止脚本
temp_password=$(head -c 200 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | cut -c1-16)
echo "$temp_password" >/root/fanxiang-arch-password.txt
chmod 600 /root/fanxiang-arch-password.txt

echo "==> 系统配置"
arch-chroot "$MNT" bash -s <<EOF
set -euo pipefail
export HOME=/root
sed -i '/^#\[multilib\]/{s/^#//;n;s/^#//}' /etc/pacman.conf
cat >/etc/pacman.d/mirrorlist <<'MIRRORS'
Server = $MIRROR/\$repo/os/\$arch
Server = https://mirrors.ustc.edu.cn/archlinux/\$repo/os/\$arch
Server = https://mirror.sjtu.edu.cn/archlinux/\$repo/os/\$arch
MIRRORS

pacman-key --init
pacman-key --populate archlinux
pacman -Syy --noconfirm
# 第一阶段装的包没跑成钩子，补一遍幂等的几项
systemd-sysusers
systemd-tmpfiles --create
ldconfig
update-ca-trust

ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime
hwclock --systohc --localtime # RTC 存本地时间，与 Windows、NixOS 保持一致
sed -i 's/^#zh_CN.UTF-8 UTF-8/zh_CN.UTF-8 UTF-8/; s/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
locale-gen
echo 'LANG=zh_CN.UTF-8' >/etc/locale.conf
echo 'KEYMAP=us' >/etc/vconsole.conf
echo '$HOSTNAME' >/etc/hostname
cat >/etc/hosts <<HOSTS
127.0.0.1 localhost
::1 localhost
127.0.1.1 $HOSTNAME.localdomain $HOSTNAME
HOSTS

# NVIDIA：initramfs 里带模块做早期 KMS，Wayland 需要 modeset
sed -i 's/^MODULES=()/MODULES=(nvidia nvidia_modeset nvidia_uvm nvidia_drm)/' /etc/mkinitcpio.conf
mkdir -p /etc/modprobe.d
printf 'options nvidia_drm modeset=1 fbdev=1\n' >/etc/modprobe.d/nvidia.conf
mkinitcpio -P

# 内核文件名不带版本号，grub-mkconfig 会把 linux-lts 排在前面；默认项指定为 linux，linux-lts 留作备用
sed -i 's/^GRUB_DEFAULT=0$/GRUB_DEFAULT="Advanced options for Arch Linux>Arch Linux, with Linux linux"/; s/^GRUB_TIMEOUT=5$/GRUB_TIMEOUT=2/; s/^GRUB_CMDLINE_LINUX_DEFAULT="loglevel=3 quiet"$/GRUB_CMDLINE_LINUX_DEFAULT="quiet"/; s/^#GRUB_DISABLE_OS_PROBER=false$/GRUB_DISABLE_OS_PROBER=true/' /etc/default/grub
grep -q '^GRUB_DEFAULT="Advanced' /etc/default/grub || echo 'GRUB_DEFAULT="Advanced options for Arch Linux>Arch Linux, with Linux linux"' >>/etc/default/grub
grep -q '^GRUB_DISABLE_OS_PROBER=true$' /etc/default/grub || echo 'GRUB_DISABLE_OS_PROBER=true' >>/etc/default/grub
grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=arch
# 固件的 "UEFI: Fanxiang ... Partition 1" 项走 \EFI\BOOT\BOOTX64.EFI，也能进 Arch
grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=arch --removable --no-nvram
grub-mkconfig -o /boot/grub/grub.cfg

ensure_group() { getent group "\$1" >/dev/null || groupadd "\$1"; }
ensure_group wheel; ensure_group storage; ensure_group power
ensure_group audio; ensure_group video; ensure_group input; ensure_group network
useradd -m -G wheel,storage,power,audio,video,input,network -s /bin/bash $USER_NAME
echo "$USER_NAME:$temp_password" | chpasswd
sed -i 's/^# %wheel ALL=(ALL:ALL) ALL$/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers
visudo -c
mkdir -p /etc/sddm.conf.d
printf '[Autologin]\nUser=%s\nSession=plasma\n' '$USER_NAME' >/etc/sddm.conf.d/autologin.conf
cat >/etc/environment <<ENV
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
XMODIFIERS=@im=fcitx
SDL_IM_MODULE=fcitx
ENV
systemctl enable NetworkManager sddm bluetooth systemd-timesyncd fstrim.timer
systemctl disable NetworkManager-wait-online.service
EOF

echo "==> 完成：$MNT"
find "$MNT/boot/EFI" -maxdepth 2 -type f -printf '%p %s bytes\n'
echo "临时密码在 /root/fanxiang-arch-password.txt，登录后用 passwd 更换"
