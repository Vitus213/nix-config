# 网络与代理策略

本文记录 J1900 透明代理网关和 artemis（macOS）的出网模型。出网默认由软路由透明代理承担，FlClash 作为按需启用的客户端保留。

## 当前模型

- 出网路径：软路由透明代理，终端与容器**直连即可**（实测 `https://www.gstatic.com/generate_204`
  直连返回 204）。
- IPv6：软路由侧已关闭，本机应用不得依赖 IPv6 出网。
- FlClash 不随系统启动，打开应用也不自动启动代理；需要本机代理时先点击启动，再按需开启系统代理或 TUN，mixed-port 为
  `127.0.0.1:7890`。
- FlClash 使用本地融合配置 `J1900 融合（含自建）`，迁自 J1900 的
  `/opt/stacks/proxy-gw/data/config.yaml`，包含 `Personal`、`Selfhost`、`SELOM` 三个 HTTP
  provider、2 个内嵌节点、25 个代理组、8 个规则源和 42 条分流规则。三个 provider 每小时独立更新，融合规则不被单一机场的订阅覆盖。J1900 后续修改融合结构时，需要重新同步本地配置。
- 迁移保留自建、校园、AI、GitHub、地区分组、DNS 分流和手选组状态。Mac 端去掉 `eth0`
  绑定与路由器专用 TUN 参数，使用 FlClash 管理的监听、TUN 和控制接口；DNS 监听限制在
  `127.0.0.1:1053`。
- 旧的“赔钱机场”和“Selom Network”两份独立订阅保留作回退。`secrets/flclash.nix`
  的旧密文只含两条地址，不能恢复融合规则、自建节点和第三个 provider。
- 与 Tailscale 共存（2026-12-12）：融合配置的 `dns.nameserver-policy` 把 `+.tailnet.samuka007.top`
  指向 `100.100.100.100`，`dns.fake-ip-filter` 含
  `DOMAIN-SUFFIX,tailnet.samuka007.top,real-ip`；应用偏好的 TUN 覆写把 `100.64.0.0/10` 加入
  `route-exclude-address`。这样开启 TUN 后 MagicDNS 仍返回真实 IP，Tailnet 流量不进 FlClash。`J1900-merged.yaml`
  已同步这两条 DNS 设置。改动前的配置和偏好备份在 `~/.local/state/flclash-tailnet-20261212/`。说明见
  [Tailnet 与跨网访问](./tailnet.md)。

## AI 服务出口白名单

J1900 的 `proxy-gw` 使用 mihomo `alpha-smart-6a80483`，源配置在
`/opt/stacks/proxy-gw/data/config.yaml`。2026-12-12 起，`🤖 AI服务` 保留手选组类型，通过
`use: [Personal, Selfhost, SELOM]` 和首尾锚定的 `filter` 只引入下表十二个精确节点，默认选择
`Personal | 🇯🇵AWS日本06 | 电信移动联通推荐`。组为空时使用 `empty-fallback: REJECT`。

| Provider | 节点                            | agy 请求       |
| -------- | ------------------------------- | -------------- |
| Personal | 🇯🇵AWS日本06 \| 电信移动联通推荐 | 通过，当前选择 |
| Personal | 🇺🇸美国圣何塞06-0.1倍            | 通过           |
| Selfhost | AU_W_HOME__PROX_GZ              | 通过           |
| Selfhost | AU_W_HOME__PROX_GZ2             | 通过           |
| Selfhost | AU_W_HOME__VI_R                 | 通过           |
| Selfhost | AU_W_HOME__XHTTP_REALITY        | 通过           |
| Selfhost | AU_W_HOME__TLS_DOWN             | 通过           |
| Selfhost | AU_W_HOME__HX_CDN               | 通过，请求最慢 |
| Selfhost | AU_W_HOME__REALITY_DOWN         | 通过           |
| SELOM    | [anytls]新加坡 [Basic] 1x 01    | 通过           |
| SELOM    | [anytls]日本 [Basic] 1x 01      | 通过           |
| SELOM    | [anytls]美国 [Basic] 1x 01      | 通过           |

节点的运行名称由 provider 前缀、`|` 和表中的节点名组成。订阅刷新后只有名称精确匹配的成员能进入此组。
需要切换时，在面板的 `🤖 AI服务`
内选择另一成员。节点改名、出口 IP 变化后，需要重新实测并更新白名单。
`profile.store-selected: true` 保存手选状态；已用配置重新加载验证日本 AWS06 的选择可以恢复。

七条澳洲家里线路是同一台家庭出口的七种传输方式。同一提示下，日本 AWS06 的请求约 3.8 秒，
澳洲家里各线路 5.0 至 7.8 秒，其中 HX_CDN 最慢。

自建的其余成员没有加入白名单：

| 节点                                                                               | 2026-12-12 实测                                                 |
| ---------------------------------------------------------------------------------- | --------------------------------------------------------------- |
| SG_VPS__PROX_GZ、SG_VPS__PROX_GZ2                                                  | 连通，agy 返回 `User location is not supported for the API use` |
| LOS_VISION_REALITY                                                                 | 一次返回 `ok`（28.3 秒），随后一次超时，复测健康检查超时        |
| LOS_XHTTP_REALITY、LOS_REALITY_UP_TLS_DOWN、LOS_XHTTP_CDN、LOS_TLS_UP_REALITY_DOWN | 健康检查失败，未发 agy 请求                                     |
| VPS 直连·圣何塞机房、US_W_VPS                                                      | 健康检查失败，未发 agy 请求                                     |
| hkust-trojan、scut-trojan                                                          | 已被 `🛠️ 自建` 的 `exclude-filter` 排除，未测                   |

既有 OpenAI、Bing、Anthropic、Google Gemini、xAI 和海外 AI 分类规则都指向此组。
`GEOSITE,category-ai-cn`
仍直接出网。这里管理的是 J1900 网关的分流，artemis 已导入的 FlClash 融合配置是独立副本，需另行同步才会包含该白名单。

验收使用 J1900 Magpie 的
`agy-cli/gemini-4-carbon`，逐一切换成员、清理对应 agy 旧连接后，十二个成员的真实请求全部返回 HTTP
200 和 `ok`，连接记录匹配所选节点。 `Personal | 🇸🇬AWS新加坡02 | 电信移动联通推荐` 返回
`User location is not supported for the API use`，未加入白名单。未携带上游凭据的 Gemini、OpenAI、Anthropic 探测分别返回 403、401、401；完整生成验收目前覆盖 agy。这些结果只反映测试时的接口可用性，IP 信誉及后续可用性尚未评估。

### 管理与回滚

控制接口为 `http://192.168.100.253:9090`，容器内配置路径是
`/root/.config/mihomo/config.yaml`。写入前备份为
`/opt/stacks/proxy-gw/data/config.yaml.bak-20261212-ai-allowlist`，备份含订阅凭据，仅保存在 root 目录。管理沿用 artemis 的设备密钥，从 artemis
SSH 到 `root@192.168.100.3`。

回滚时恢复该备份，再以 `PUT /configs`、请求体
`{"path":"/root/.config/mihomo/config.yaml"}` 重新加载配置，并将 `🤖 AI服务` 选回 `🛠️ 自建`。
候选配置先用容器内 `/mihomo -t -f <配置路径>` 验证。

J1900 主机经 `proxygw-shim` 出网，源地址为 `192.168.100.254`。
清理 agy 旧连接时同时匹配该地址、`ss -Htnp` 中 agy 的源端口及
`daily-cloudcode-pa.googleapis.com`、`cloudcode-pa.googleapis.com`、`aicode.googleapis.com`。
单连接删除使用 `DELETE /connections/{id}`；`DELETE /connections` 会关闭全部连接。
查询参数 `?id=…` 仍会命中全连接删除路由。

官方字段和 API 说明见 [代理组配置](https://wiki.metacubex.one/config/proxy-groups/)、
[控制 API](https://wiki.metacubex.one/api/)、
[连接删除路由源码](https://github.com/MetaCubeX/mihomo/blob/Meta/hub/route/connections.go)。

## 硬性约束

1. **任何网络设置相关的变更必须先与用户同步**，经确认后再落地。
2. 不得引入指向 `127.0.0.1:7890` / `host.docker.internal:7890`
   的代理配置（brew 环境、proxychains、`.env` 文件、docker 容器环境等）。
3. `~/.docker/config.json` 不配置 `proxies`
   段——它会静默给所有新建容器注入代理环境变量，代理失效时容器会 crash loop（hindsight 曾因此挂掉，见
   [Hindsight 记忆后端](./hindsight.md) 故障排查）。
4. brew 走 nju 镜像直连（`modules/darwin/apps.nix` 的 `homebrew_mirror_env`），不叠加代理 env。

## 融合配置保存与恢复

FlClash 的本地配置及缓存位于
`~/Library/Application Support/com.follow.clash/`，由应用管理，不写入公开 Git 或 Nix
store。迁移前的数据库、偏好和配置备份位于
`~/.local/state/flclash-j1900-migration-20261207/backup/`；同级 `source/`
保留 J1900 源配置、provider 与规则缓存，`J1900-merged.yaml`
是已适配 macOS 的导入文件。这些文件包含订阅凭据，目录仅本人可读。

重新导入时，在 FlClash 的配置页选择本地文件 `J1900-merged.yaml`
并切换到该配置。provider 和规则源会通过各自 URL 重新下载；已有缓存由应用按配置隔离。回退时选择旧的独立订阅；完整恢复迁移前状态时，先退出 FlClash，再恢复备份中的数据库、配置目录和偏好。2026-12-07 在 FlClash
0.9.4 自带内核的独立实例中验证：三个 provider 加载节点数分别为 `Personal=61`、`Selfhost=17`、
`SELOM=29`，14 个手选组状态与 J1900 一致，显式代理请求 `https://www.gstatic.com/generate_204`
返回 204。桌面应用已选中新配置并生成对应运行配置；本次未打开系统代理或 TUN。远程截屏被 macOS 拒绝，未取得 GUI 截图。

## 历史遗留清理记录（2026-10-17）

- 删除 `home/darwin/proxy/`（proxychains 配置与 symlink）。
- `modules/darwin/apps.nix` 移除注入 brew 激活环境的 `HTTP(S)_PROXY=127.0.0.1:7890`。
- 删除 `scripts/darwin_set_proxy.py`（向 nix daemon plist 注入 `192.168.5.101:7890`
  的旧脚本，该地址已不在当前网段）。
- `~/.docker/config.json` 移除 `proxies.default` 段，并 `--force-recreate` 重建 hindsight 容器。
- `~/work/shopping-console/.env.local` 删除 `HTTP(S)_PROXY` 行。

## 排查速查

```bash
curl -sS -o /dev/null -w '%{http_code}\n' https://www.gstatic.com/generate_204  # 出网是否正常（期望 204）
env | grep -i proxy                         # 会话内是否残留代理变量（应无）
docker inspect <容器> --format '{{json .Config.Env}}' | grep -i proxy  # 容器是否被注入代理（应无）
scutil --proxy                               # 系统代理（应全 0）
```

若外网不通：先区分「直连故障」与「残留代理配置」——后者会表现为 connection refused / Unable to
connect，且 `env` 或容器 Env 里能看到 `7890` 字样。
