{
  config,
  lib,
  pkgs,
  ...
}:
let
  ximRecovery = pkgs.writeShellApplication {
    name = "fcitx5-xim-recover";
    runtimeInputs = with pkgs; [
      gnugrep
      systemd
      xprop
    ];
    text = ''
      if ! xprop -root XIM_SERVERS 2>/dev/null | grep -q '@server=fcitx'; then
        systemctl --user restart fcitx5-daemon.service
      fi
    '';
  };

  rimeDataDir = "${pkgs.fcitx5-rime}/share/rime-data";
  rimeDefaultCustom = ./default.custom.yaml;
  rimeFlypyCustom = ./double_pinyin_flypy.custom.yaml;
  rimeFcitx5Custom = ./fcitx5.custom.yaml;
  rimeDeployStamp = "${rimeDefaultCustom}:${rimeFlypyCustom}:${rimeFcitx5Custom}:${pkgs.fcitx5-rime}";
in
{
  catppuccin.fcitx5.enable = false;
  xdg.configFile = {
    "fcitx5/config" = {
      source = ./config;
      force = true;
    };
    "fcitx5/profile" = {
      source = ./profile;
      # every time fcitx5 switch input method, it will modify ~/.config/fcitx5/profile,
      # so we need to force replace it in every rebuild to avoid file conflict.
      force = true;
    };
    "fcitx5/conf/classicui.conf" = {
      source = ./classicui.conf;
      force = true;
    };
    "fcitx5/conf/rime.conf" = {
      source = ./rime.conf;
      force = true;
    };
    "fcitx5/conf/notifications.conf" = {
      source = ./notifications.conf;
      force = true;
    };
    # Disable the package autostart entry so only the Home Manager service owns Fcitx.
    "autostart/org.fcitx.Fcitx5.desktop".text = ''
      [Desktop Entry]
      Type=Application
      Name=Fcitx 5
      Hidden=true
    '';
  };
  xdg.dataFile."fcitx5/themes/mocha-pink".source = ./mocha-pink;

  # Write Rime custom patches as writable 0644 files (avoiding Nix store 1970 mtime
  # and 0444 read-only sync copies) and rebuild Rime staging artifacts only on change.
  home.activation.deployRime = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    rimeDir="${config.xdg.dataHome}/fcitx5/rime"
    stampFile="$rimeDir/.hm-deploy-hash"
    expectedStamp="${rimeDeployStamp}"

    if [ -z "''${DRY_RUN:-}" ]; then
      ${pkgs.coreutils}/bin/mkdir -p "$rimeDir"

      install_managed() {
        local src="$1"
        local dst="$2"
        if [ -L "$dst" ] || [ ! -f "$dst" ] || [ ! -w "$dst" ] || ! ${pkgs.diffutils}/bin/cmp -s "$src" "$dst"; then
          local tmp="$dst.hm-tmp.$$"
          ${pkgs.coreutils}/bin/install -m 0644 "$src" "$tmp"
          ${pkgs.coreutils}/bin/mv -f "$tmp" "$dst"
        fi
      }

      install_managed "${rimeDefaultCustom}" "$rimeDir/default.custom.yaml"
      install_managed "${rimeFlypyCustom}" "$rimeDir/double_pinyin_flypy.custom.yaml"
      install_managed "${rimeFcitx5Custom}" "$rimeDir/fcitx5.custom.yaml"

      if [ -d "$rimeDir/sync" ]; then
        ${pkgs.coreutils}/bin/chmod -R u+w "$rimeDir/sync" 2>/dev/null || true
      fi

      needDeploy=0
      if [ ! -f "$stampFile" ] \
        || [ "$(${pkgs.coreutils}/bin/cat "$stampFile" 2>/dev/null || true)" != "$expectedStamp" ] \
        || [ ! -f "$rimeDir/build/default.yaml" ] \
        || [ ! -f "$rimeDir/build/double_pinyin_flypy.schema.yaml" ]; then
        needDeploy=1
      fi

      if [ "$needDeploy" -eq 1 ]; then
        tmpBuild="$rimeDir/build.hm-tmp.$$"
        ${pkgs.coreutils}/bin/rm -rf "$tmpBuild"
        ${pkgs.coreutils}/bin/mkdir -p "$tmpBuild"
        if ${pkgs.librime}/bin/rime_deployer --build "$rimeDir" "${rimeDataDir}" "$tmpBuild"; then
          ${pkgs.coreutils}/bin/rm -rf "$rimeDir/build"
          ${pkgs.coreutils}/bin/mv -f "$tmpBuild" "$rimeDir/build"
          printf '%s\n' "$expectedStamp" > "$stampFile"
        else
          ${pkgs.coreutils}/bin/rm -rf "$tmpBuild"
          echo "warning: rime_deployer --build failed; keeping previous build directory" >&2
        fi
      fi

      # Safely reload running Fcitx5 via D-Bus without disrupting voiceless-fcitx5-bridge;
      # skip silently in headless/non-DBus environments.
      if [ -z "''${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ -S "/run/user/$(${pkgs.coreutils}/bin/id -u)/bus" ]; then
        export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(${pkgs.coreutils}/bin/id -u)/bus"
      fi
      if [ -n "''${DBUS_SESSION_BUS_ADDRESS:-}" ] && ${pkgs.systemd}/bin/busctl --user status org.fcitx.Fcitx5 >/dev/null 2>&1; then
        ${pkgs.systemd}/bin/busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 ReloadConfig >/dev/null 2>&1 || true
        ${pkgs.systemd}/bin/busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 ReloadAddonConfig s rime >/dev/null 2>&1 || true
        ${pkgs.systemd}/bin/busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 ReloadAddonConfig s notifications >/dev/null 2>&1 || true
      fi
    fi
  '';
  # Trigger Niri's on-demand XWayland before Fcitx registers its XIM server.
  systemd.user.services.fcitx5-daemon.Service.ExecStartPre = "${pkgs.xprop}/bin/xprop -root";
  systemd.user.services.fcitx5-xim-recovery = {
    Unit = {
      Description = "Recover the Fcitx5 XIM server after XWayland restarts";
      After = [
        "graphical-session.target"
        "fcitx5-daemon.service"
      ];
      ConditionEnvironment = "DISPLAY";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${ximRecovery}/bin/fcitx5-xim-recover";
    };
  };
  systemd.user.timers.fcitx5-xim-recovery = {
    Unit = {
      Description = "Periodically verify the Fcitx5 XIM server";
      PartOf = [ "graphical-session.target" ];
    };
    Timer = {
      OnBootSec = "10s";
      OnUnitActiveSec = "10s";
      Unit = "fcitx5-xim-recovery.service";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5.waylandFrontend = true;
    fcitx5.addons = with pkgs; [
      qt6Packages.fcitx5-configtool # GUI for fcitx5
      fcitx5-gtk # gtk im module

      fcitx5-rime # Rime Ice with the double_pinyin_flypy schema
    ];
  };
}
