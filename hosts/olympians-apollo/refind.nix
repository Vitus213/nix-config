# apollo 的 rEFInd 安装器包装。
#
# nixpkgs 的 rEFInd 模块把每代 generation 都生成成一级图标，并按菜单位置选默认项。
# 这里先跑上游安装器，再对生成的 refind.conf 做后处理：
# - 旧 generation 折进最新一代的子菜单（rEFInd 里按 F2 / Insert / Tab），主菜单只留一个 NixOS 图标；
# - 追加梵想盘上 Arch 的链式启动项，保持 scanfor manual，不做自动扫描；
# - 把 rEFInd 二进制同步到 \EFI\BOOT\BOOTX64.EFI，固件丢失 NVRAM 项时走兜底路径同样进 rEFInd。
{
  lib,
  pkgs,
  config,
  ...
}:
let
  inherit (config.boot.loader) refind efi;

  # 字段需与 nixpkgs nixos/modules/system/boot/loader/refind/refind.nix 的
  # refindInstallConfig 保持一致，上游改字段时这里要跟着改。
  refindInstallConfig = pkgs.writeText "refind-install.json" (
    builtins.toJSON {
      nixPath = config.nix.package;
      efiBootMgrPath = pkgs.efibootmgr;
      refindPath = refind.package;
      efiMountPoint = efi.efiSysMountPoint;
      fileSystems = config.fileSystems;
      luksDevices = config.boot.initrd.luks.devices;
      canTouchEfiVariables = efi.canTouchEfiVariables;
      efiRemovable = refind.efiInstallAsRemovable;
      maxGenerations = if refind.maxGenerations == null then 0 else refind.maxGenerations;
      hostArchitecture = pkgs.stdenv.hostPlatform.parsed.cpu;
      timeout = if config.boot.loader.timeout != null then config.boot.loader.timeout else 10;
      extraConfig = refind.extraConfig;
      additionalFiles = refind.additionalFiles;
    }
  );

  upstreamInstaller = pkgs.replaceVarsWith {
    src = "${pkgs.path}/nixos/modules/system/boot/loader/refind/refind-install.py";
    isExecutable = true;
    replacements = {
      python3 = pkgs.python3.withPackages (ps: [ ps.psutil ]);
      configPath = refindInstallConfig;
    };
  };

  postProcess = pkgs.writers.writePython3Bin "refind-postprocess" { } (
    builtins.readFile ./refind-postprocess.py
  );

  # 梵想盘 ESP（/dev/nvme0n1p1）的 PARTUUID；Arch 的 GRUB 装在 \EFI\arch\grubx64.efi。
  fanxiangEspPartUuid = "d622b8d9-1955-4025-b242-c9147a7fa67d";
  extraEntries = pkgs.writeText "refind-extra.conf" ''
    menuentry "Arch (Fanxiang)" {
      icon /EFI/refind/themes/rEFInd-minimal/icons/os_arch.png
      volume ${fanxiangEspPartUuid}
      loader /EFI/arch/grubx64.efi
    }
  '';
in
{
  system.build.installBootLoader = lib.mkForce (
    pkgs.writeShellScript "refind-install" ''
      set -euo pipefail
      ${upstreamInstaller} "$@"
      ${postProcess}/bin/refind-postprocess "${efi.efiSysMountPoint}/efi/refind/refind.conf" ${extraEntries}
      # 激活脚本由 switch-to-configuration 以空 PATH 运行，命令必须写绝对路径
      ${pkgs.coreutils}/bin/mkdir -p "${efi.efiSysMountPoint}/efi/boot"
      ${pkgs.coreutils}/bin/cp "${refind.package}/share/refind/refind_x64.efi" "${efi.efiSysMountPoint}/efi/boot/BOOTX64.EFI"
      ${pkgs.coreutils}/bin/sync -f "${efi.efiSysMountPoint}"
    ''
  );
}
