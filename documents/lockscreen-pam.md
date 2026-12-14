# Noctalia 锁屏 PAM 与解锁延迟

## 当前声明配置：原生 Noctalia 5.5.0（2026-11-15）

Apollo 在 11 月 13 日已部署原生 Noctalia
5.5.0 并完成真实错误/正确密码解锁验收；该记录对应升级前实现。11 月 15 日已将正式 PAM
helper 部署到 Apollo，新 Noctalia 服务运行且 IPC 正常；尚未重新进行密码验收。下文 2026-08-15 的延迟数据为历史证据，不能作为本轮原生实现的测量结果。

当前声明链路是 `hypridle` → `noctalia msg session lock` → 原生 Noctalia 锁屏 → `noctalia-pam-helper`
→ PAM → Niri 解锁。input 固定到 `6bcea5968d17b7750e27f19f1827dce1a31bbc98`，包含正式 helper 实现。
`overlays/noctalia/default.nix` 通过 Meson `-Dpam_service=noctalia-lock` 绑定专用栈；不再修改
`LockScreen::tryAuthenticate()`，旧 `dedicated-pam.patch` 已删除，也不使用运行时环境变量切换服务。

`modules/nixos/desktop/security.nix` 保留专用 `security.pam.services.noctalia-lock`，以一次
`pam_unix`
校验避免完整 login 栈的重复认证、空口令探测与 keyring 解密。helper 只认证调用用户，不接收参数，经有版本的 stdin/stdout 协议交换密码和结果；不为整个 shell 添加权限。它调用
`pam_authenticate`、`pam_acct_mgmt` 和成功后的 `pam_setcred(PAM_REFRESH_CRED)`，不调用
`pam_open_session`。非特权 account 检查的 `PAM_AUTHINFO_UNAVAIL`、`PAM_CRED_INSUFFICIENT`
被允许，其他非成功结果拒绝解锁。源码依据：[正式 helper](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/src/auth/pam_helper_main.cpp)。

`just test linux` 对 Apollo、Athena 和 Generic 检查服务安装路径和认证顺序，要求仅有一次 `pam_unix`
和末尾的 `pam_deny`，禁止 `auth` 中出现 `nullok`。Linux 上的 `just check`
和 CI 还会核对生成文件与服务文本是否逐字节一致。单独核对文件可运行
`nix build .#checks.x86_64-linux.pam-files --no-link`。这些检查不会触发锁屏或密码认证。

Meson 将 `${prefix}/${libexecdir}/noctalia/noctalia-pam-helper`
编译为绝对路径，并在该目录安装 helper。正常 Nix 包无需设置 `NOCTALIA_PAM_HELPER_PATH`
或修改 PATH；shell 先查自身旁边的 helper，再查编译时安装路径。来源：[Meson 定义](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/meson.build#L310)、
[定位逻辑](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/src/auth/pam_authenticator.cpp#L138-L173)。

新包已构建，CLI 启动、helper 动态链接、错误参数/空输入/协议版本不匹配的拒绝分支已执行；二进制含
`noctalia-lock`
服务名。Apollo 已 switch，新 Noctalia 进程运行该包；未触发实际 PAM 密码校验或主动锁定。11 月 13 日的密码验收不能替代新 helper 的本人错误/正确密码复测。

greetd 登录及 `greetd.enableGnomeKeyring` 保留，GNOME
Keyring 仍由登录阶段解锁。Apollo 当前声明通过 Noctalia Greeter
1.7.0 图形界面输入密码后进入桌面，图形登录尚未部署或完成真实密码验收，见
[登录与钥匙环](./greetd-login-keyring.md)；桌面 Noctalia 5.5.0 和 `noctalia-lock`
PAM 栈保持不变。锁屏不重新解锁 keyring，不修改默认集合或密钥保存策略。锁屏声明
`grace_period_seconds=0`、`allow_empty_password=false`、
`fingerprint=false`，立即生效；空闲策略继续由 hypridle 独占。

### 升级前验收记录与复测边界

2026-11-13 11:12，用户在已激活的修正版 `test`
系统亲自输入密码，自动化未读取或注入密码。结合用户完成确认、`noctalia.service`
journal 与当前 IPC 状态，记录如下：

- 11:12:19.491 请求锁屏，11:12:19.517 已锁定，11:12:21.156 请求解锁。
- 11:12:30.270 再次请求锁屏，11:12:30.279 已锁定。
- 11:12:31 出现 `pam_unix(noctalia-lock:auth)` 认证失败，11:12:33.271 返回 `rc=7`；未请求解锁。
- 11:12:34.923 后续认证请求解锁；检查时 IPC `locked=false`，Shell 与 hypridle 均 active。

两次成功解锁的 account 阶段均出现
`pam_unix(noctalia-lock:account): setuid failed: Operation not permitted`。上游 5.5.0 的
`src/auth/pam_authenticator.cpp` 在密码认证成功后容许
`PAM_AUTHINFO_UNAVAIL`，用于非特权锁屏无法读取 shadow 的场景；这不是禁用密码认证，本轮错误密码已实际被拒绝。普通日志未输出 account 返回码，不将该警告描述为 account 检查成功，也未测量输入提交到完成的认证耗时。

修正版激活、真实解锁验收与最终 `switch` 已完成，运行系统与开机 profile 均指向同一修正版，见
[迁移说明](./noctalia-v5.md#备份与本机-test-切换)。后续复测仍由本人输入错误/正确密码，不绕过认证、不读取密码。20 分钟锁屏、20 分半关屏、suspend/resume、重新登录与重启尚未实测。

## 历史问题：旧版输入密码后等待约 10 秒

以下 2026-08-15 记录来自旧 Quickshell 锁屏链路，保留用于解释专用 PAM 服务的由来。历史环境变量、服务名与部署命令不是当前 v5 用法。

## 诊断结论（2026-08-15）

锁屏链路：`hypridle` → `noctalia-shell ipc call lockScreen lock` → quickshell 的
`WlSessionLock`（noctalia-shell 内置锁屏，非 swaylock）→ quickshell PAM 子进程认证 → niri 解锁会话。

三次真实解锁的 journal 时间戳（`journalctl --user -u noctalia-shell`）显示 10 秒全部消耗在 PAM 认证阶段，niri 在认证完成的同一毫秒即
`unlocking session`：

```
11:27:42  提交密码
   +3.5s  unix-early 探测（pam_unix nullok 空检查也要验证哈希）
   +7.0s  pam_gnome_keyring 解密 login keyring
   +7.0s  pam_unix 再验证两次（likeauth + try_first_pass）
11:27:53  PAM 完成 → niri: unlocking session
```

根因分解：

1. **锁屏使用完整的 `/etc/pam.d/login` 栈**（noctalia 默认），该栈为 greetd/登录设计：
   - `unix-early`（`optional ... likeauth nullok`）：即使密码还没输入也会做一次哈希探测，实测 3.55 秒（隔离实验：单条
     `pam_unix.so nullok`，T+3536ms 才弹出 Password 提示）
   - `pam_gnome_keyring`：用密码解密 login keyring，实测约 3 秒
   - `pam_unix sufficient ... try_first_pass`：再次验证密码
2. **密码哈希成本过高**：`initialHashedPassword` 使用 `scrypt rounds=11`（`$7$`
   前缀），单次验证实测 1741/1771/1748 ms。栈中每次 pam_unix 运行都要重新计算。

quickshell 源码确认（`src/services/pam/subprocess.cpp`）：PAM 子进程只调用 `pam_start_confdir` +
`pam_authenticate` + `pam_end`，不运行 account/session 阶段。

社区佐证：noctalia 官方支持 `NOCTALIA_PAM_SERVICE` 环境变量指定锁屏 PAM 服务（`LockContext.qml`
读取该变量）；同类做法见 quickshell 官方 lockscreen 示例与社区 gist（allmeta/f52b6619）。

## 历史修复（2026-08-15）

### 1. 专用锁屏 PAM 服务（当时已实施）

- `modules/nixos/desktop/security.nix` 新增
  `security.pam.services.noctalia-lock`（仅一次 pam_unix 校验，无 nullok 探测、无 gnome-keyring）
- `home/linux/gui/base/noctalia/default.nix` 的 noctalia-shell.service 注入
  `NOCTALIA_PAM_SERVICE=noctalia-lock`

生成的 `/etc/pam.d/noctalia-lock` auth 段只有：

```text
auth sufficient pam_unix.so likeauth try_first_pass
auth required pam_deny.so
```

效果验证（错误密码结构测试）：Password 提示从 T+3536ms 提前到 T+1ms。

### 2. 降低密码哈希成本（当时已实施）

将 `vars/default.nix` 的 `initialHashedPassword` 从 scrypt
rounds=11（`$7$`）换成 yescrypt 默认 rounds=8（`$y$`）：

- scrypt rounds=11 单次验证：1741 ms
- 新 yescrypt 哈希单次验证：17 ms（本机实测，密码一致）

替换后解锁总时长约 0.1 秒（单次 pam_unix 验证 + 少量开销）。

操作：由本人在终端执行 `mkpasswd -m yescrypt -s` 生成新哈希，经 `crypt()`
往返校验确认与登录密码一致后写入 `vars/default.nix`（注释同步为
`generated by mkpasswd -m yescrypt -s`），再执行 `just local`。

注意：`users.mutableUsers = false` 且 `/etc/shadow` 在每次 activation 重新生成， `vars/default.nix`
里的哈希是 vitus 和 root 密码的唯一来源；替换后两台主机的登录密码即改为新哈希对应的密码（同一密码，无变化）。

## 历史安全权衡（2026-08-15）

- 专用锁屏服务不解锁 gnome-keyring：登录时 greetd 已解锁（`greetd.enableGnomeKeyring`），会话内 keyring 保持解锁，锁屏不解锁它无功能损失。
- yescrypt 默认 rounds 的离线暴力破解成本低于 scrypt
  rounds=11，但仍远高于在线攻击门槛（锁屏进程非特权、每次尝试仍需完整 PAM 流程）；本机登录主通道是 SSH
  key。

## 当前回滚方式

按 [Noctalia v5 迁移](./noctalia-v5.md) 的完整顺序恢复备份的旧系统、Home Manager
generation、配置目录链接、旧 JSON/QML 和 Niri 调用，并恢复旧 `noctalia-shell`
与 hypridle。仅改变环境变量不能回滚构建时固定的 PAM 服务；仅恢复系统包也不足以恢复已迁移的配置和快捷键。

历史哈希调整是独立变更，本轮不修改或回滚密码哈希。历史记录中的
`just local`、旧服务 journal 和环境变量仅描述 2026-08-15 的操作，不作为本轮验收命令。
