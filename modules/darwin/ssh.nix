{
  services.openssh.enable = true;

  # SSH 保留密码登录（交互式密码由 PAM 校验），关闭键盘交互式挑战应答。
  environment.etc."ssh/sshd_config.d/200-password-auth.conf".text = ''
    PasswordAuthentication yes
    KbdInteractiveAuthentication no
  '';
}
