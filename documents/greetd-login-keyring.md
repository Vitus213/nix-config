# 登录与钥匙环（greetd + tuigreet + gnome-keyring）

apollo 开机显示 tuigreet，输入登录密码后进入 niri，PAM 同时用这个密码解锁 login keyring。配置在
`modules/nixos/desktop.nix`（`services.greetd`）与 `modules/nixos/desktop/security.nix`
（`security.pam.services.greetd.enableGnomeKeyring`）。

## 当前配置如何工作

- `default_session`：tuigreet 以独立的 `greeter` 系统用户运行，`--cmd $HOME/.wayland-session`
  在登录后以登录用户的身份启动 niri。greeter 不能与登录用户同 uid：greetd 在用户会话建立约 5 秒后才结束 greeter 会话，同 uid 时 greeter 会话会先为该用户启动一个没有密码的 gnome-keyring 守护进程，登录密码解锁的是它，随后它随 greeter 会话退出，keyring 重新锁定并再次弹框。
- `modules.desktop.autoLogin.enable`：控制 greetd `initial_session`
  自动登录。自动登录走 greetd 的 unauthenticated 路径，跳过整个 PAM auth 阶段， `pam_gnome_keyring`
  拿不到密码，login
  keyring 保持锁定，第一个读密钥的应用（自启动的 Slack）会弹密码框。apollo 关闭；athena 与 generic 保持开启，这两台机器上 keyring 需要手动解锁一次。
- 解锁链：auth 阶段 `pam_gnome_keyring.so` 记住密码，session 阶段 `auto_start` 启动
  `gnome-keyring-daemon --login` 并把密码写进它的 stdin，守护进程初始化时解锁 login
  keyring。前提是 login keyring 密码与登录密码一致。
- 锁屏不重新解锁 keyring，见 [Noctalia 锁屏解锁延迟修复](./lockscreen-pam.md)。

## 验证

登录后：

```bash
journalctl -b | grep gkr-pam
busctl --user get-property org.freedesktop.secrets /org/freedesktop/secrets/collection/login org.freedesktop.Secret.Collection Locked
nix eval .#nixosConfigurations.apollo.config.modules.desktop.autoLogin.enable
```

journal 依次出现
`unable to locate daemon control file`、`stashed password to try later in open session`、
`gnome-keyring-daemon started properly`，并且没有 `gcr-prompter: starting password prompt`；
`Locked` 为 `b false`；eval 为 `false`。

## 回滚

在 apollo 的 `hosts/olympians-apollo/default.nix` 设置 `modules.desktop.autoLogin.enable = true`
即恢复自动登录，代价是每次开机手动输入一次 keyring 密码。
