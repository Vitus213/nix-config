# Tailnet 与跨网访问

三台日常机器都接入同一个 Headscale tailnet（`headscale.samuka007.top`）。带 artemis 出门后，
`192.168.100.0/24` 不可直达，主机之间的访问依赖本文的地址和路由。

## 地址

| 主机    | Tailnet 地址  | MagicDNS 名                     | 局域网地址                          |
| ------- | ------------- | ------------------------------- | ----------------------------------- |
| apollo  | `100.64.0.17` | `apollo.tailnet.samuka007.top`  | `192.168.100.4`                     |
| athena  | `100.64.0.18` | `athena.tailnet.samuka007.top`  | `192.168.100.11`（WiFi 备用 `.12`） |
| artemis | `100.64.0.20` | `artemis.tailnet.samuka007.top` | `192.168.100.5`                     |

地址表只有一处：`vars/networking.nix` 的
`hostsAddr`。Tailnet 地址由 Headscale 分配，节点重新注册后可能变化，届时同步更新该表。

## SSH

- `ssh apollo`、`ssh athena`、`ssh artemis`
  走 Tailnet 地址。在家时 Tailscale 经局域网直连，出门后跨网可达，不依赖 DNS。
- `ssh apollo-lan`、`ssh athena-lan`、`ssh artemis-lan`
  保留局域网地址，在 Tailscale 不可用时使用；认证方式与直接连 `192.168.*` 相同。
- `/etc/ssh/ssh_known_hosts`
  为三台登记了主机名、MagicDNS 名和局域网地址，同一台机器的三种写法共用一把 host key。
- `ssh j1900` 仍是 `192.168.100.3`，依赖下文的子网路由才能在出门后访问。

密钥与授权见 [Homelab SSH Key](./homelab-ssh-key-romantic.md)。

## J1900 子网路由

J1900 不由本仓库管理，以下是手工完成的步骤（Debian 13，2026-12-12）：

1. 按官方说明添加 `https://pkgs.tailscale.com/stable/debian trixie` apt 源并安装
   `tailscale`（1.106.5）。
2. `/etc/sysctl.d/99-tailscale.conf` 固化 `net.ipv4.ip_forward = 1` 与
   `net.ipv6.conf.all.forwarding = 1`。
3. 入网并宣告路由：

   ```bash
   tailscale up --login-server=https://headscale.samuka007.top \
     --advertise-routes=192.168.100.0/24 --accept-dns=false --accept-routes=false
   ```

   J1900 的默认路由是透明代理网关 `192.168.100.253`，不使用 MagicDNS，也不接受其他节点的路由。

**当前状态（2026-12-12）**：节点 `j1900` 已入网，Tailnet 地址 `100.64.0.26`，归属
`zhzvitus@gmail.com`； `192.168.100.0/24`
已批准并生效，重启 tailscaled 后仍会宣告。`ssh j1900`、Magpie（`192.168.100.3:3425`）、软路由
`192.168.100.1` 都可以经它从外网访问。

### Headscale 侧的三件事

Headscale 在 `public-node`（`43.139.31.220`，主机 SSH 端口 `2222`）上运行，命令行用
`headscale -c /etc/headscale/config.yaml` 经 unix socket 操作。

- **入网不必走浏览器。** 网页注册经 SSO 回调会报 `Bad Request`，Headscale 日志是
  `state not found: named cookie not present`。直接用 J1900 当前 AuthURL 里的 id：

  ```bash
  headscale auth register --auth-id <hskey-authreq-…> --user zhzvitus@gmail.com --force
  headscale nodes approve-routes -i <节点 ID> -r 192.168.100.0/24 --force
  ```

- **只批准路由不会下发。** 这套 Headscale 的策略是数据库模式的
  `grants`，要让它真正生效，还需在策略里加一条
  `{"src": ["zhzvitus@gmail.com"], "dst": ["192.168.100.0/24"], "ip": ["*"]}`，用
  `headscale policy set -f` 写入。因此只有归属 `zhzvitus@gmail.com`
  的节点（athena、artemis、j1900）收到这条路由；apollo 归属 `tagged-devices`，收不到，在家不受影响。
- **`tailscale up` 被超时打断会丢掉 `--advertise-routes`。** 在 J1900 上用
  `tailscale set --advertise-routes=192.168.100.0/24` 固化。

### 局域网内主机不绕行子网路由

Linux 节点接受的子网路由在 table 52，它的 ip
rule（5270）优先于 main。apollo 和 athena 常驻在该局域网，不处理的话，发往网关 `192.168.100.253`
的流量会先经 Tailscale 绕到 J1900 再回来。
`hosts/_shared/lan-bypass-tailscale.nix`（两台都导入）在开机时添加：

```bash
ip rule add to 192.168.100.0/24 priority 2500 lookup main
```

依据是
[Tailscale 官方对局域网与子网路由重叠的处理](https://tailscale.com/docs/reference/troubleshooting/network-configuration/lan-traffic-overlapping-subnets)。这条规则按目的网段匹配，与 J1900 是否已宣告路由无关；不在该局域网时 main 里没有对应路由，会继续落到后面的规则。

## Artemis

- macOS 客户端需开启接受子网路由，否则不会安装 `192.168.100.0/24` 的路由。已执行
  `Tailscale set --accept-routes`；在家时局域网接口的直连路由仍优先，`192.168.100.3`、`192.168.100.253`
  走 `en0`，子网路由在 `utun4` 上作为备选。
- macOS 的 Tailscale 网络服务不应有手工 DNS。2026-12-12 之前它的 DNS 被写死为
  `223.6.6.6`，查询经透明代理网关被返回Fake-IP（`198.18.*`），`ssh athena.tailnet.samuka007.top`
  因此失败。清除后恢复为 `100.100.100.100`：

  ```bash
  networksetup -getdnsservers Tailscale    # 期望 There aren't any DNS Servers set
  ```

- FlClash 与 Tailscale 共存的三处设置（详见[网络与代理策略](./network-proxy.md)）：融合配置的
  `dns.nameserver-policy` 把 `+.tailnet.samuka007.top` 交给 `100.100.100.100`；`dns.fake-ip-filter`
  让该域名返回真实 IP；应用偏好的 TUN 覆写把 `100.64.0.0/10` 加入
  `route-exclude-address`，开启 TUN 时 Tailnet 流量不进 FlClash。

## 排障速查

```bash
tailscale status                                   # 节点在线状态
tailscale debug prefs | grep -E 'CorpDNS|RouteAll' # 是否使用 MagicDNS、是否接受路由
ip rule show                                       # 2500（局域网绕行）应排在 5210–5270（Tailscale）之前
scutil --dns | grep -B2 -A3 tailnet                # macOS：tailnet 域应指向 100.100.100.100
route -n get 100.64.0.18                           # macOS：应走 Tailscale 的 utun 接口
```

MagicDNS 名解析到 `198.18.*`，说明查询被代理的 Fake-IP 接管；`ssh <host>` 用固定地址不受影响。
