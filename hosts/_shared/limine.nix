# Apollo 和 Athena 共用的 x86_64 UEFI 菜单，主机只声明代数上限和其他系统。
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.boot.loader) efi limine;

  # 用浅色网格生成渐变，让菜单与倒计时所在的中间区域保持明亮。
  wallpaper = pkgs.runCommand "limine-background.png" { } ''
    ${pkgs.python3.withPackages (ps: [ ps.pillow ])}/bin/python3 - "$out" <<'PY'
    import sys
    from PIL import Image

    colors = bytes.fromhex("""
        c5ced1 e8e8e4 f9f9f2 eff8ed d4ede6
        d9e6e1 ecf1ea f5f6ee f1f5ed d8eee9
        d3dce0 e8ebe7 f3f3ed e7edec c8dbe4
        b7bbcd d5d2db e9e7e6 d5dce3 b2c7d8
    """)
    grid = Image.frombytes("RGB", (5, 4), colors)
    grid.resize((1280, 720), Image.Resampling.BICUBIC).save(sys.argv[1], "PNG")
    PY
  '';

  # 两个相邻的 CP437 字形拼成一枚 16×16 图标，避开菜单树使用的单线框字符。
  icons = {
    nixos = "╒╕";
    history = "╓╖";
    windows = "╘╛";
    arch = "╙╜";
  };
  menuFont = pkgs.runCommand "limine-menu.f20" { } ''
    ${pkgs.python3}/bin/python3 - "$out" <<'PY'
    import gzip
    import struct
    import sys
    from pathlib import Path

    with gzip.open("${pkgs.kbd}/share/consolefonts/default8x16.psfu.gz") as source:
        magic, version, start, _, count, size, height, width = struct.unpack("<8I", source.read(32))
        if (magic, version, count, size, height, width) != (0x864AB572, 0, 256, 16, 16, 8):
            raise ValueError("Expected a 256-glyph 8x16 PSF2 font")
        source.seek(start)
        # 上下各留两行，延伸线框的竖笔以保持展开的目录树连贯。
        glyphs = [
            glyph[:1] * 2 + glyph + glyph[-1:] * 2
            for glyph in struct.unpack("16s" * count, source.read(count * size))
        ]

    def icon(pair, rows):
        pixels = bytes.fromhex(rows)
        for side, slot in enumerate(pair.encode("cp437")):
            glyphs[slot] = bytes(2) + pixels[side::2] + bytes(2)

    icon("${icons.nixos}",   "0000 198c 0cd8 0cf0 7f66 7f6c 0c38 f81f f81f 1c30 36fe 66fe 0f30 1b30 3198 0000")
    icon("${icons.history}", "0000 07e0 1ff8 381c 318c 3186 f986 7186 21c6 00e6 3066 380c 1c3c 0ff0 03c0 0000")
    icon("${icons.windows}", "0000 7e7e 7e7e 7e7e 7e7e 7e7e 7e7e 0000 0000 7e7e 7e7e 7e7e 7e7e 7e7e 7e7e 0000")
    icon("${icons.arch}",    "0180 0180 03c0 03c0 07e0 07e0 0df0 0ef0 1ff8 1ff8 3e7c 3c38 7c3e 7c3e f00f c003")
    Path(sys.argv[1]).write_bytes(b"".join(glyphs))
    PY
  '';
in
{
  boot.loader = {
    grub.enable = false;
    systemd-boot.enable = false;
    timeout = 2;
    limine = {
      enable = true;
      efiInstallAsRemovable = false;
      additionalFiles."limine/menu.f20" = menuFont;
      extraConfig = ''
        term_font: boot():/limine/menu.f20
        term_font_size: 8x20
      '';
      style = {
        wallpapers = [ wallpaper ];
        interface = {
          resolution = "1920x1080";
          branding = lib.toUpper config.networking.hostName;
          brandingColor = "173653";
          helpHidden = true;
          helpColor = "344858";
          helpColorBright = "123F65";
        };
        graphicalTerminal = {
          font = {
            scale = "2x2";
            spacing = 0;
          };
          foreground = "173653";
          background = "FFF5F6F8";
          margin = 24;
          palette = "202832;982F3C;24663D;805B10;274E88;713A78;304D60;495565";
        };
      };

      # 只修饰标题和说明，保留安装器生成的启动参数与完整回滚列表。
      extraInstallCommands = ''
        esp=${lib.escapeShellArg efi.efiSysMountPoint}
        digest=$(${pkgs.coreutils}/bin/b2sum < "$esp/limine/menu.f20")
        ${pkgs.gnused}/bin/sed -E -i \
          -e "/^term_font: /s/$/#''${digest%% *}/" \
          -e 's|^/NixOS$|/${icons.nixos}  NixOS|' \
          -e 's|^/\+NixOS generations$|/${icons.history}  NixOS generations|' \
          -e 's|^/Windows$|/${icons.windows}  Windows|' \
          -e 's|^/Arch \(Fanxiang\)$|/${icons.arch}  Arch (Fanxiang)|' \
          -e 's|^comment: (Generation [0-9]+, )?NixOS .*\((Linux [^)]+)\), built on ([0-9-]+) .*$|comment: \1\2  /  \3|' \
          "$esp/limine/limine.conf"
        ${pkgs.coreutils}/bin/mkdir -p "$esp/efi/boot"
        ${pkgs.coreutils}/bin/cp --remove-destination "$esp/efi/limine/BOOTX64.EFI" "$esp/efi/boot/BOOTX64.EFI.tmp"
        ${pkgs.coreutils}/bin/mv -fT "$esp/efi/boot/BOOTX64.EFI.tmp" "$esp/efi/boot/BOOTX64.EFI"
        ${pkgs.coreutils}/bin/sync -f "$esp"
      '';
    };
  };

  assertions = [
    {
      assertion = !limine.enrollConfig;
      message = "Styling the Limine menu after installation would invalidate the enrolled configuration hash.";
    }
  ];
}
