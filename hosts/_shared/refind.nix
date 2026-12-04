# rEFInd 引导链（apollo、athena 共用），导入即启用：rEFInd-minimal 主题与安装器包装。
#
# nixpkgs 的 rEFInd 模块把每代 generation 都生成成一级图标，并按菜单位置选默认项。
# 这里先跑上游安装器，再对生成的 refind.conf 做后处理：
# - 旧 generation 折进最新一代的子菜单（rEFInd 里按 F2 / Insert / Tab），主菜单只留一个 NixOS 图标；
# - 追加主机在 modules.boot.refind.extraEntries 里声明的链式启动项，保持 scanfor manual，不做自动扫描；
# - 在 \EFI\BOOT\ 放 rEFInd 二进制和一份立即链式加载正式目录的 refind.conf，固件丢失 NVRAM 项时走兜底路径同样进 rEFInd。
#
# 主机用上游选项写各自的差异：boot.loader.timeout、boot.loader.refind.maxGenerations，
# 以及 boot.loader.refind.extraConfig 里排在生成项之前的手工 stanza（如 Windows）。
{
  lib,
  pkgs,
  config,
  refind-minimal,
  ...
}:
let
  inherit (config.boot.loader) refind efi;
  cfg = config.modules.boot.refind;

  refindMinimalTheme = refind-minimal;
  refindMinimalFiles = lib.filesystem.listFilesRecursive refindMinimalTheme;
  refindMinimalThemeFiles =
    (builtins.listToAttrs (
      map (path: {
        name = builtins.unsafeDiscardStringContext (
          "themes/rEFInd-minimal/${lib.removePrefix "${refindMinimalTheme}/" (toString path)}"
        );
        value = path;
      }) refindMinimalFiles
    ))
    // {
      "themes/rEFInd-minimal/icons/os_linux.png" = refindMinimalTheme + "/icons/os_nixos.png";
    };
  # NixOS 模块只安装 refind_x64.efi；补上官方 icons/，主题缺的图标会回退到这里
  refindStockIcons = pkgs.refind + "/share/refind/icons";
  refindStockIconFiles = lib.mapAttrs' (
    name: _: lib.nameValuePair "icons/${name}" (refindStockIcons + "/${name}")
  ) (builtins.readDir refindStockIcons);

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

  extraEntries = pkgs.writeText "refind-extra.conf" cfg.extraEntries;
in
{
  options.modules.boot.refind.extraEntries = lib.mkOption {
    type = lib.types.str;
    default = "";
    description = ''
      追加在 NixOS 生成项之后的手工 stanza（rEFInd stanza 语法），例如另一块盘上的系统；为空时不追加。
    '';
  };

  config = {
    # 与 rEFInd 互斥；主机再打开任何一个都会在求值时报冲突
    boot.loader.grub.enable = false;
    boot.loader.systemd-boot.enable = false;

    boot.loader.refind = {
      enable = true;
      # 内联 rEFInd-minimal 的 theme.conf，去掉 hideui 里的 label 以显示选中项文字。
      # 主机的手工 stanza 排在这些主题行之后、模块生成的 NixOS 项之前。
      extraConfig = lib.mkBefore ''
        hideui singleuser,hints,arrows,badges
        icons_dir themes/rEFInd-minimal/icons
        banner themes/rEFInd-minimal/background.png
        banner_scale fillscreen
        selection_big themes/rEFInd-minimal/selection_big.png
        selection_small themes/rEFInd-minimal/selection_small.png
        showtools shutdown
        scanfor manual
      '';
      additionalFiles = refindStockIconFiles // refindMinimalThemeFiles;
    };

    system.build.installBootLoader = lib.mkForce (
      pkgs.writeShellScript "refind-install" ''
        set -euo pipefail
        ${upstreamInstaller} "$@"
        ${postProcess}/bin/refind-postprocess "${efi.efiSysMountPoint}/efi/refind/refind.conf" ${extraEntries}
        # 激活脚本由 switch-to-configuration 以空 PATH 运行，命令必须写绝对路径
        ${pkgs.coreutils}/bin/mkdir -p "${efi.efiSysMountPoint}/efi/boot"
        ${pkgs.coreutils}/bin/cp "${refind.package}/share/refind/refind_x64.efi" "${efi.efiSysMountPoint}/efi/boot/BOOTX64.EFI"
        # rEFInd 只读自身目录的 refind.conf，兜底目录没有配置时只出内置菜单；这里让它立即链式加载正式目录。
        ${pkgs.coreutils}/bin/cp ${pkgs.writeText "refind-fallback.conf" ''
          timeout -1
          scanfor manual
          menuentry "rEFInd" {
            loader /EFI/refind/BOOTX64.EFI
          }
        ''} "${efi.efiSysMountPoint}/efi/boot/refind.conf"
        ${pkgs.coreutils}/bin/sync -f "${efi.efiSysMountPoint}"
      ''
    );
  };
}
