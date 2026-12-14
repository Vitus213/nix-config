{
  myvars,
  lib,
  outputs,
  ...
}:
# 无密钥主机不能留下依赖个人凭据的 SSH 块或用户链接。
let
  username = myvars.username;
  check =
    hm:
    let
      sshConfig = hm.home.file.".ssh/config".text;
    in
    {
      sshHasHomelabBlock = lib.hasInfix "Host 192.168.*" sshConfig;
      hasSecretLinks = lib.any (lib.hasPrefix ".secrets/") (builtins.attrNames hm.home.file);
      hasSudoLink = hm.home.file ? ".secrets/apollo-sudo-password";
    };
  hmUser = name: outputs.nixosConfigurations.${name}.config.home-manager.users.${username};
in
{
  apollo = check (hmUser "apollo");
  generic = check (hmUser "generic");
  hestia = check (hmUser "hestia");
  athena = check (hmUser "athena");
  hermes = check outputs.homeConfigurations.hermes.config;
}
