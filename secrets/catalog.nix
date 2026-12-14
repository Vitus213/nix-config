{ lib, mysecrets, ... }:
let
  common = [
    "alias-for-work.nushell"
    "github_token"
    "nix-access-tokens"
    "omp-keys"
    "wakatime-api-key"
    "boxlite-api-key"
    "boxlite-backoffice-api-key"
  ];
  desktop = [
    "ssh-key-romantic"
    "totp-secrets.conf"
  ];
in
{
  # 独立 Home Manager 以当前用户解密，age-home 没有 owner 选项。
  userSecrets =
    {
      owner ? null,
      nixos ? false,
    }:
    lib.genAttrs (common ++ lib.optionals nixos desktop) (
      name:
      {
        file = "${mysecrets}/${name}.age";
        mode = "0400";
      }
      // lib.optionalAttrs (owner != null) { inherit owner; }
    );

  etcLinks = [
    "nix-access-tokens"
    "github_token"
    "alias-for-work.nushell"
    "wakatime-api-key"
  ]
  ++ desktop;
}
