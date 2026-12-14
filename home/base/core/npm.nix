{
  config,
  lib,
  mylib,
  pkgs,
  ...
}:
{
  home.packages = with pkgs; [
    bun # omp 等用户级 `bun install -g` 的运行时
    pnpm
  ];

  # make `npm install -g <pkg>` happy
  #
  # mainly used to install npm packages that updates frequently
  # such as gemini-cli, claude-code, etc.
  home.activation.backupExistingNpmrc =
    lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ]
      (
        mylib.mkBackupExistingScript {
          inherit pkgs;
          target = "${config.home.homeDirectory}/.npmrc";
          managedPatterns = [ "/nix/store/*-home-manager-files/.npmrc" ];
          label = "npm configuration";
        }
      );

  home.file.".npmrc" = {
    force = true;
    text = ''
      prefix=${config.home.homeDirectory}/.npm
    '';
  };
}
