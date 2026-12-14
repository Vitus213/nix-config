# vitus 在 apollo 的登录 / sudo 密码：代理自行切换系统时由 scripts/activate-apollo.sh
# 经 ~/.secrets/apollo-sudo-password（home/base/core/secrets-links.nix 生成的软链）读取。
# 只在 apollo 声明；任何以 vitus 运行的进程都能读到，等同该主机免密 sudo。
{
  config,
  lib,
  mysecrets,
  myvars,
  ...
}:
{
  age.secrets.apollo-sudo-password = lib.mkIf config.modules.secrets.desktop.enable {
    file = "${mysecrets}/apollo-sudo-password.age";
    mode = "0400";
    owner = myvars.username;
  };
}
