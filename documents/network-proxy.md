# 网络与代理策略

本文记录 artemis（macOS）当前的网络出网模型与配置约束。出网默认由软路由透明代理承担，FlClash 作为按需启用的客户端保留。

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
