{
  config,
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
  #
  # The prefix is an environment variable, not a `~/.npmrc` in the store:
  # `npm login` writes its token into `~/.npmrc`, which has to stay writable.
  home.sessionVariables.NPM_CONFIG_PREFIX = "${config.home.homeDirectory}/.npm";
}
