{
  lib,
  config,
  pkgs,
  agenix,
  mysecrets,
  ...
}:
with lib;
let
  cfg = config.modules.secrets;
  mkSymlink = config.lib.file.mkOutOfStoreSymlink;

  catalog = import ./catalog.nix { inherit lib mysecrets; };
in
{
  imports = [
    agenix.homeManagerModules.default
  ];

  options.modules.secrets = {
    home.enable = mkEnableOption "Home Manager secrets via agenix";
  };

  config = mkIf cfg.home.enable {
    home.packages = [ agenix.packages.${pkgs.stdenv.hostPlatform.system}.default ];
    age.identityPaths = [
      "${config.home.homeDirectory}/.ssh/hermes"
      "${config.home.homeDirectory}/.ssh/id_ed25519"
      "${config.home.homeDirectory}/.ssh/id_rsa"
    ];
    assertions = [
      {
        assertion = config.age.identityPaths != [ ];
        message = "modules.secrets.home.enable is true, but age.identityPaths is empty.";
      }
    ];
    age.secrets = catalog.userSecrets { };
    # agenix Home Manager 模块的 secret.path 含字面量 `${XDG_RUNTIME_DIR}`，软链需展开为具体路径。
    xdg.configFile."agenix/github_token".source = mkSymlink (
      lib.replaceStrings [ "\${XDG_RUNTIME_DIR}" ] [ "/run/user/1000" ]
        config.age.secrets.github_token.path
    );
  };
}
