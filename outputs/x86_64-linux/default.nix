{
  system,
  specialArgs,
  mkHome,
}:
let
  inherit (specialArgs) nixpkgs home-manager;
  inherit (nixpkgs) lib;
  desktop = import ../../hosts/_shared/desktop.nix;
  hosts = {
    apollo = {
      dir = ../../hosts/olympians-apollo;
      profile = desktop;
      personal = true;
      iso = true;
    };
    athena = {
      dir = ../../hosts/olympians-athena;
      profile = desktop;
      personal = true;
    };
    generic = {
      dir = ../../hosts/olympians-generic;
      profile = desktop;
      iso = true;
    };
    hestia = {
      dir = ../../hosts/hestia;
      profile = {
        nixos-modules = [ ];
        home-modules = [ ../../home/linux/tui.nix ];
      };
    };
  };

  mkHost =
    name:
    {
      dir,
      profile,
      personal ? false,
      iso ? false,
    }:
    nixpkgs.lib.nixosSystem {
      inherit system specialArgs;
      modules =
        lib.optional personal ../../secrets/nixos.nix
        ++ profile.nixos-modules
        ++ [
          dir
          { networking.hostName = name; }
          home-manager.nixosModules.home-manager
          (mkHome (
            profile.home-modules
            ++ [
              (dir + "/home.nix")
              ../../hosts/_shared/without-secrets.nix
            ]
          ))
        ]
        ++ lib.optional personal { modules.secrets.desktop.enable = lib.mkDefault true; }
        ++ lib.optional iso {
          image.modules.iso = {
            # 安装介质沿用上游的 10 秒，避免和主机启动菜单的等待时间冲突。
            boot.loader.timeout = lib.mkImageMediaOverride 10;
            isoImage = {
              makeEfiBootable = true;
              makeUsbBootable = true;
            };
          };
        };
    };
  nixosConfigurations = lib.mapAttrs mkHost hosts;
in
{
  inherit nixosConfigurations;

  # NixOS 将全部 PAM 服务写入同一个 derivation，文件比对留在构建阶段。
  checks.pam-files =
    let
      pkgs = nixpkgs.legacyPackages.${system};
      verify =
        name: machine:
        let
          inherit (machine.config) environment security;
        in
        lib.optionalString (environment.etc ? "pam.d/noctalia-lock") ''
          echo "Checking ${name} lock screen PAM file"
          printf '%s' ${lib.escapeShellArg security.pam.services.noctalia-lock.text} | cmp - ${
            environment.etc."pam.d/noctalia-lock".source
          }
        '';
    in
    pkgs.runCommand "check-pam-files" { } ''
      ${lib.concatStrings (lib.mapAttrsToList verify nixosConfigurations)}
      touch "$out"
    '';

  packages = lib.mapAttrs (
    name: host:
    let
      build = nixosConfigurations.${name}.config.system.build;
    in
    if host.iso or false then build.images.iso else build.toplevel
  ) hosts;

  homeConfigurations.hermes = home-manager.lib.homeManagerConfiguration {
    pkgs = import nixpkgs {
      inherit system;
      config.allowUnfree = true;
    };
    extraSpecialArgs = specialArgs;
    modules = [
      ../../secrets/home.nix
      ../../home/linux/tui.nix
      ../../hosts/olympians-hermes/home.nix
      {
        modules.secrets.home.enable = true;
        programs.home-manager.enable = true;
      }
    ];
  };
}
