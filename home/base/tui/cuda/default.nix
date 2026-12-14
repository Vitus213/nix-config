{
  lib,
  pkgs,
  osConfig ? null,
  ...
}:
let
  developmentHost =
    osConfig != null
    && builtins.elem (osConfig.networking.hostName or "") [
      "apollo"
      "athena"
    ];
in
{
  home.packages = lib.optionals developmentHost [ (pkgs.callPackage ./package.nix { }) ];
}
