# 登录与钥匙环（Noctalia Greeter + greetd + gnome-keyring）

Apollo 当前声明开机先显示全屏图形登录界面：Noctalia Greeter 显示 `dome.jpg`
壁纸与时钟，本人输入登录密码后，greetd 经 PAM 认证并解锁 login
keyring，再进入 niri 和启动 Slack 等自启动应用。配置入口为 `hosts/olympians-apollo/default.nix` 的
`services.displayManager.noctalia-greeter`，共享 greetd 逻辑在
`modules/nixos/desktop.nix`，钥匙环集成在 `modules/nixos/desktop/security.nix` 的
`security.pam.services.greetd.enableGnomeKeyring`。

## 当前配置如何工作

- 登录界面使用已锁定 nixpkgs 自带的 `noctalia-greeter` 1.7.0，无需更新 flake input。默认用户来自
  `myvars.username`（`vitus`），默认会话为 `niri`；预选用户不代表自动登录。壁纸直接引用 wallpapers
  input 的 `jpg/dome.jpg`，以 `crop`
  填充，登录前无需挂载用户壁纸目录。时钟启用并位于登录面板上方，`time_format = "{:%H:%M}"`；输出缩放为
  `1.24`，禁止空密码认证。
- Apollo 的 `modules.desktop.autoLogin.enable` 保持默认 `false`，不生成 greetd
  `initial_session`。图形 greeter 使用独立的 `greeter`
  系统用户；认证前不进入 vitus 的桌面。greeter 不能与登录用户同 uid：greetd 在用户会话建立约 5 秒后才结束 greeter 会话，同 uid 时 greeter 会话会先为该用户启动一个没有密码的 gnome-keyring 守护进程，登录密码解锁的是它，随后它随 greeter 会话退出，keyring 重新锁定并再次弹框。
- 共享模块仅在未启用 Noctalia Greeter 时配置 tuigreet。回退命令使用
  `--cmd '$HOME/.wayland-session'`，保留 `$HOME`
  到登录用户的会话中展开，避免提前取 greeter 的家目录。Athena 与 generic 仍显式开启
  `autoLogin`，其自动登录行为保持不变。
- 解锁链：auth 阶段 `pam_gnome_keyring.so` 记住密码，session 阶段 `auto_start` 启动
  `gnome-keyring-daemon --login` 并把密码写进它的 stdin，守护进程初始化时解锁 login
  keyring。前提是 login keyring 密码与登录密码一致。
- 自动登录走 greetd 的 unauthenticated 路径，跳过整个 PAM auth 阶段， `pam_gnome_keyring`
  拿不到密码。login
  keyring 保持锁定，第一个读密钥的应用（例如自启动的 Slack）会弹密码框。因此 Athena 与 generic 上仍需手动解锁一次。
- 桌面仍使用原生 Noctalia 5.5.0；它的 `noctalia-lock`
  PAM 栈独立于开机登录。锁屏不重新解锁 keyring，见
  [Noctalia 锁屏解锁延迟修复](./lockscreen-pam.md)。

配置字段依据 Noctalia Greeter 1.7.0 的
[配置文档](https://github.com/noctalia-dev/noctalia-greeter/blob/v1.7.0/docs/user/configuration.md)。

## 验证与部署边界

系统求值、整机构建与隔离预览已完成；尚未部署、重启或进行本人密码验收。 `sudo -n -l`
已确认部署需要输入 sudo 密码，不能把声明配置视作运行系统已经生效。

求值与构建命令：

```bash
nix eval .#nixosConfigurations.apollo.config.services.displayManager.noctalia-greeter.enable
nix eval .#nixosConfigurations.apollo.config.services.displayManager.noctalia-greeter.package.version
nix eval .#nixosConfigurations.apollo.config.services.greetd.settings --json
nix eval .#nixosConfigurations.apollo.config.modules.desktop.autoLogin.enable
nix build .#nixosConfigurations.apollo.config.system.build.toplevel
```

实测：greeter 启用、版本 `1.7.0`、`default_session` 使用独立 `greeter` 用户且无
`initial_session`、自动登录为 `false`，整机构建成功；`just test` 与 `nixfmt --check`
通过。隔离预览用 headless wlroots 与生成的 `greeter.toml` 实际渲染出 `dome.jpg` 壁纸、上方时钟、用户
`vitus`、密码框与默认会话 `Niri`，`HEADLESS-1` 缩放 `1.24`。预览使用不存在的 greetd
socket，界面显示 “Login service is
unavailable” 属预期；预览只确认外观，不能替代真实 greetd/PAM 登录。

部署由本人在终端执行
`sudo nixos-rebuild switch --flake .#apollo`，再通过重新登录或重启验收。本人先输入错误密码，应留在图形登录界面；输入正确密码后进入 niri，并确认只在开机登录界面输入一次密码，Slack 自启动时没有 keyring 密码框。登录后检查：

```bash
journalctl -b -u greetd
journalctl -b | grep gkr-pam
busctl --user get-property org.freedesktop.secrets /org/freedesktop/secrets/collection/login org.freedesktop.Secret.Collection Locked
```

journal 应能确认密码经过 greetd 的 PAM 认证与 keyring 解锁，`Locked` 应为 `b false`，且没有
`gcr-prompter: starting password prompt`。记录实际壁纸、时钟、缩放、错误/正确密码结果和Slack 启动情况后，才能认定本轮图形登录链路验收完成。

Slack 的加载超时崩溃修复仍由 4.53.287 overlay 提供；先解锁 keyring 消除已知的 Secret
Service 等待触发条件，不保证消除其他崩溃，详见 [浏览器与工作协作应用](./work-apps.md)。

## 回滚

在 `hosts/olympians-apollo/default.nix` 将 `services.displayManager.noctalia-greeter.enable` 改为
`false`，重新构建并部署后即恢复共享模块的 tuigreet 登录。保持
`modules.desktop.autoLogin.enable = false`，仍通过登录密码解锁 keyring。

若再设置 `modules.desktop.autoLogin.enable = true`，则恢复自动进入桌面；代价是每次开机后 login
keyring 仍锁定，第一个读密钥的应用会重新弹出 keyring 密码框。
