{
  config,
  lib,
  mysecrets,
  myvars,
  pkgs,
  ...
}:
let
  enabled = pkgs.stdenv.hostPlatform.isDarwin || config.modules.secrets.desktop.enable;
in
{
  age.secrets.flclash-subscriptions = lib.mkIf enabled {
    file = "${mysecrets}/flclash-subscriptions.json.age";
    mode = "0400";
    owner = myvars.username;
  };
}
