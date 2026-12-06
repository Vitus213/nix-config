{
  nixpkgs,
  pre-commit-hooks,
  ...
}@inputs:
let
  inherit (inputs.nixpkgs) lib;
  mylib = import ../lib { inherit lib; };
  myvars = import ../vars { inherit lib; };

  # Make shared variables and flake inputs available to all module constructors.
  genSpecialArgs = _system: inputs // { inherit mylib myvars; };

  # This is the args for all the haumea modules in this folder.
  args = {
    inherit
      inputs
      lib
      mylib
      myvars
      genSpecialArgs
      ;
  };

  # modules for each supported system
  nixosSystems = {
    x86_64-linux = import ./x86_64-linux (args // { system = "x86_64-linux"; });
  };
  darwinSystems = {
    aarch64-darwin = import ./aarch64-darwin (args // { system = "aarch64-darwin"; });
  };
  allSystems = nixosSystems // darwinSystems;
  allSystemNames = builtins.attrNames allSystems;
  nixosSystemValues = builtins.attrValues nixosSystems;
  darwinSystemValues = builtins.attrValues darwinSystems;
  allSystemValues = nixosSystemValues ++ darwinSystemValues;

  # Helper function to generate a set of attributes for each system
  forAllSystems = func: (nixpkgs.lib.genAttrs allSystemNames func);

  mkPreCommit =
    system: write:
    let
      pkgs = nixpkgs.legacyPackages.${system};
    in
    pre-commit-hooks.lib.${system}.run {
      src = mylib.relativeToRoot ".";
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
  # Add attribute sets into outputs, for debugging
  debugAttrs = {
    inherit
      nixosSystems
      darwinSystems
      allSystems
      allSystemNames
      ;
  };

  # NixOS Hosts
  nixosConfigurations = lib.attrsets.mergeAttrsList (
    map (it: it.nixosConfigurations or { }) nixosSystemValues
  );

  # macOS Hosts
  darwinConfigurations = lib.attrsets.mergeAttrsList (
    map (it: it.darwinConfigurations or { }) darwinSystemValues
  );

  # home-manager standalone Hosts
  homeConfigurations = lib.attrsets.mergeAttrsList (
    map (it: it.homeConfigurations or { }) allSystemValues
  );

  # Packages
  packages = forAllSystems (
    system:
    (allSystems.${system}.packages or { })
    // lib.optionalAttrs (system == "x86_64-linux") {
      cuda-dev =
        inputs.self.nixosConfigurations.athena.pkgs.callPackage ../home/base/tui/cuda/package.nix
          { };
    }
  );

  # Eval Tests for all NixOS & darwin systems.
  evalTests = lib.lists.all (it: it.evalTests == { }) allSystemValues;

  checks = forAllSystems (
    system:
    let
      pkgs = nixpkgs.legacyPackages.${system};
      evalTestsPassed = allSystems.${system}.evalTests == { };
    in
    {
      # eval-tests per system
      eval-tests = pkgs.runCommand "eval-tests" { } ''
        if [ "${if evalTestsPassed then "true" else "false"}" != "true" ]; then
          echo "eval tests failed for ${system}" >&2
          exit 1
        fi
        touch "$out"
      '';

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
