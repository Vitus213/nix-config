{ pkgs, ... }:
{
  home.packages =
    with pkgs;
    (lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [
      obsidian
    ]);
}
