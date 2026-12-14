{
  nixpkgs,
  pre-commit-hooks,
  ...
}@inputs:
let
  inherit (nixpkgs) lib;
  mylib = import ../lib { inherit lib; };
  myvars = import ../vars { inherit lib; };
  specialArgs = inputs // {
    inherit mylib myvars;
  };

  # 两个系统模块共用 Home Manager 策略，独立 Home Manager 直接接收 specialArgs。
  mkHome = modules: {
    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      backupFileExtension = "home-manager.backup";
      extraSpecialArgs = specialArgs;
      users.${myvars.username}.imports = modules;
    };
  };

  platforms = lib.mapAttrs (system: dir: import dir { inherit system specialArgs mkHome; }) {
    x86_64-linux = ./x86_64-linux;
    aarch64-darwin = ./aarch64-darwin;
  };
  forAllSystems = lib.genAttrs (builtins.attrNames platforms);
  inherit (platforms.x86_64-linux) nixosConfigurations homeConfigurations;
  inherit (platforms.aarch64-darwin) darwinConfigurations;

  evalTestsBySystem = lib.mapAttrs (
    system: outputs:
    let
      dir = ./. + "/${system}/tests";
      suites = lib.filterAttrs (_: type: type == "directory") (builtins.readDir dir);
      args = { inherit lib myvars outputs; };
      tests = lib.mapAttrs' (
        name: _:
        lib.nameValuePair "test-${name}" {
          expr = import (dir + "/${name}/expr.nix") args;
          expected = import (dir + "/${name}/expected.nix") args;
        }
      ) suites;
    in
    assert tests != { };
    builtins.seq (lib.debug.throwTestFailures {
      description = "${system} eval tests";
      failures = lib.runTests tests;
    }) true
  ) platforms;

  mkPreCommit =
    system: write:
    let
      pkgs = nixpkgs.legacyPackages.${system};
    in
    pre-commit-hooks.lib.${system}.run {
      src = ../.;
      hooks = {
        nixfmt = {
          enable = true;
          settings.width = 100;
          entry = lib.mkIf (!write) "${pkgs.nixfmt}/bin/nixfmt --check --width=100";
        };
        typos = {
          enable = true;
          settings = {
            inherit write;
            configPath = ".typos.toml";
            exclude = "rime-data/";
          };
        };
        prettier = {
          enable = true;
          package = pkgs.prettier;
          settings = {
            inherit write;
            check = !write;
            # prettier 3 拒绝同时传 --check 与 --list-different
            list-different = write;
            configPath = ".prettierrc.yaml";
          };
        };
      };
    };
in
{
  inherit
    nixosConfigurations
    darwinConfigurations
    homeConfigurations
    evalTestsBySystem
    ;
  evalTests = lib.all lib.id (builtins.attrValues evalTestsBySystem);
  packages = lib.mapAttrs (
    system: platform:
    (platform.packages or { })
    // lib.optionalAttrs (system == "x86_64-linux") {
      cuda-dev = nixosConfigurations.athena.pkgs.callPackage ../home/base/tui/cuda/package.nix { };
    }
  ) platforms;

  # 部署命令只查主机类型，不求值系统闭包。
  deploymentTargets =
    lib.mapAttrs (_: _: "nixos") nixosConfigurations
    // lib.mapAttrs (_: _: "darwin") darwinConfigurations
    // lib.mapAttrs (_: _: "home") homeConfigurations;

  checks = forAllSystems (
    system:
    let
      pkgs = nixpkgs.legacyPackages.${system};
    in
    (platforms.${system}.checks or { })
    // {
      eval-tests =
        assert evalTestsBySystem.${system};
        pkgs.runCommand "eval-tests" { } ''touch "$out"'';

      pre-commit-check = mkPreCommit system false;
    }
  );

  # Development Shells
  devShells = forAllSystems (
    system:
    let
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      default = pkgs.mkShell {
        packages = with pkgs; [
          # fix https://discourse.nixos.org/t/non-interactive-bash-errors-from-flake-nix-mkshell/33310
          bashInteractive
          # fix `cc` replaced by clang, which causes nvim-treesitter compilation error
          gcc
          # Nix-related
          nixfmt
          deadnix
          statix
          # spell checker
          typos
          # code formatter
          prettier
        ];
        name = "dots";
        inherit (mkPreCommit system true) shellHook;
      };
    }
  );

  # Format the nix code in this flake
  formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);
}
