{
  config,
  myvars,
  ...
}:
let
  homeDir = config.users.users."${myvars.username}".home;
in
{
  # https://github.com/LnL7/nix-darwin/blob/master/modules/programs/gnupg.nix
  # try `pkill gpg-agent` if you have issues(such as `no pinentry`)
  programs.gnupg.agent = {
    enable = true;
    enableSSHSupport = false;
  };

  # enable logs for debugging
  launchd.user.agents.gnupg-agent.serviceConfig = {
    StandardErrorPath = "${homeDir}/Library/Logs/gnupg-agent.stderr.log";
    StandardOutPath = "${homeDir}/Library/Logs/gnupg-agent.stdout.log";
  };

  # SSH 保留密码登录（交互式密码由 PAM 校验），关闭键盘交互式挑战应答。
  environment.etc."ssh/sshd_config.d/200-password-auth.conf".text = ''
    PasswordAuthentication yes
    KbdInteractiveAuthentication no
  '';
}
