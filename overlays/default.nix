args:
let
  entries = builtins.readDir ./.;
  isOverlay =
    name: type:
    (type == "directory" && builtins.pathExists (./. + "/${name}/default.nix"))
    || (type == "regular" && name != "default.nix" && builtins.match ".*\\.nix" name != null);
  names = builtins.filter (name: isOverlay name entries.${name}) (builtins.attrNames entries);
in
map (name: import (./. + "/${name}") args) names
