{
  lib,
  outputs,
  ...
}:
# 检查 NixOS 写入 PAM 文件的原文。实际文件由 checks.pam-files 比对。
let
  services = lib.filterAttrs (
    _: machine: machine.config.environment.etc ? "pam.d/noctalia-lock"
  ) outputs.nixosConfigurations;
in
lib.mapAttrs (
  _: machine:
  let
    inherit (machine.config) environment security;
    file = environment.etc."pam.d/noctalia-lock";
    text = security.pam.services.noctalia-lock.text;
    auth = lib.filter (lib.hasPrefix "auth ") (lib.splitString "\n" text);
  in
  {
    installed = file.enable && file.target == "pam.d/noctalia-lock";
    authStack = map (builtins.match "auth ([^ ]+) [^ ]*/([^ /]+).*") auth;
    hasGnomeKeyring = lib.hasInfix "gnome_keyring" text;
    hasNullokProbe = lib.any (lib.hasInfix "nullok") auth;
  }
) services
