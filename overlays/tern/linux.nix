{
  lib,
  symlinkJoin,
  writeShellApplication,
  makeDesktopItem,
  bashInteractive,
  git,
  zenity,
  glib,
  glib-networking,
  gsettings-desktop-schemas,
  gst_all_1,
  vulkan-loader,
  libglvnd,
  wayland,
  libxkbcommon,
  libxcb,
  gtk3,
  webkitgtk_4_1,
  libwpe,
  libwpe-fdo,
  pipewire,
  libpulseaudio,
}:
let
  runtimeLibraries = [
    vulkan-loader
    libglvnd
    wayland
    libxkbcommon
    libxcb
    glib
    gtk3
    webkitgtk_4_1
    libwpe
    libwpe-fdo
    pipewire
    libpulseaudio
  ];
  launcher = writeShellApplication {
    name = "tern";
    runtimeInputs = [
      git
      zenity
      glib.bin
    ];
    runtimeEnv.SHELL = lib.getExe bashInteractive;
    text = ''
      tern="''${XDG_DATA_HOME:-$HOME/.local/share}/tern/build/tern"
      if [[ ! -x "$tern" ]]; then
        echo "请从 https://build.stencil.so/tern 下载 Linux x86_64 安装包，将 tern 安装到 $tern" >&2
        exit 127
      fi

      # 保留原版 ELF，供更新器原地替换。仅给 nix-ld 补齐动态加载的库。
      export NIX_LD_LIBRARY_PATH="${lib.makeLibraryPath runtimeLibraries}:/run/opengl-driver/lib:''${NIX_LD_LIBRARY_PATH:-/run/current-system/sw/share/nix-ld/lib}"
      export GIO_EXTRA_MODULES="${glib-networking}/lib/gio/modules''${GIO_EXTRA_MODULES:+:$GIO_EXTRA_MODULES}"
      export XDG_DATA_DIRS="${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}''${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}"
      export GST_PLUGIN_SYSTEM_PATH_1_0="${lib.getLib gst_all_1.gst-plugins-base}/lib/gstreamer-1.0''${GST_PLUGIN_SYSTEM_PATH_1_0:+:$GST_PLUGIN_SYSTEM_PATH_1_0}"
      exec "$tern" "$@"
    '';
  };
in
symlinkJoin {
  name = "tern-stencil";
  paths = [
    launcher
    (makeDesktopItem {
      name = "so.stencil.tern";
      desktopName = "Tern";
      comment = "Stencil native terminal workspace";
      exec = "tern";
      icon = "utilities-terminal";
      terminal = false;
      categories = [
        "System"
        "TerminalEmulator"
      ];
      startupWMClass = "so.stencil.tern";
      extraConfig."X-TerminalArgExec" = "-e";
    })
    (makeDesktopItem {
      name = "so.stencil.tern.url";
      desktopName = "Tern";
      exec = "tern --open-url %u";
      icon = "utilities-terminal";
      noDisplay = true;
      terminal = false;
      mimeTypes = [ "x-scheme-handler/tern" ];
      startupWMClass = "so.stencil.tern";
    })
  ];

  meta = {
    description = "NixOS launcher for the user-installed Stencil Tern terminal";
    homepage = "https://stencil.so/tern";
    platforms = [ "x86_64-linux" ];
    mainProgram = "tern";
  };
}
