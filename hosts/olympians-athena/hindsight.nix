{ ... }:
# Hindsight：agent 长期记忆后端（omp memory.backend = hindsight）。
# 服务端为单容器（内嵌 PostgreSQL），原跑在 artemis（macOS colima），
# 2026-10 迁到 athena 常驻，由局域网内的 OMP 客户端访问。
# 数据卷由 artemis 的 docker 卷 hindsight-data 导出导入，见 documents/hindsight.md。
# 容器后端（podman）由 modules/nixos/desktop/virtualisation.nix 统一提供。
let
  containerName = "hindsight";
  envFile = "/run/${containerName}/llm.env";
  # Magpie 网关上的 GLM-5.4 分组；此前是 codex/gpt-6.3-astra（2026-12-25 换出，见 documents/hindsight.md）。
  llmModel = "auto/glm-5.4";
in
{
  virtualisation.oci-containers.containers.${containerName} = {
    image = "ghcr.io/vectorize-io/hindsight:latest";
    autoStart = true;
    # 内嵌 PostgreSQL 并行构建向量索引时需约 509 MiB 共享内存。
    extraOptions = [ "--shm-size=1g" ];
    ports = [
      "8888:8888" # REST API：omp memory backend
      "9999:9999" # Web UI
    ];
    environment = {
      # 容器重建后用同一标识回收后台作业。
      HINDSIGHT_API_WORKER_ID = "athena-hindsight";
      HINDSIGHT_API_LLM_PROVIDER = "openai";
      HINDSIGHT_API_LLM_BASE_URL = "http://192.168.100.3:3425/v1";
      HINDSIGHT_API_LLM_MODEL = llmModel;
      # 心智模型刷新与 Reflect 共用整项任务的时限，包含多轮检索和增量编辑。
      HINDSIGHT_API_REFLECT_WALL_TIMEOUT = "900";
      # 显式传入归并模型，优先于旧 systemd 配置追加到 llm.env 的值。
      HINDSIGHT_API_CONSOLIDATION_LLM_MODEL = llmModel;
      # 归并层负责重试并拆分批次。
      HINDSIGHT_API_CONSOLIDATION_LLM_TIMEOUT = "240";
      HINDSIGHT_API_CONSOLIDATION_LLM_MAX_RETRIES = "0";
    };
    environmentFiles = [ envFile ];
    volumes = [ "hindsight-data:/home/hindsight/.pg0" ];
  };

  # 每次启动从 agenix 取 Magpie key，避免沿用旧上游的凭据。
  systemd.services."podman-${containerName}" = {
    serviceConfig = {
      RuntimeDirectory = containerName;
      RuntimeDirectoryMode = "0700";
    };
    preStart = ''
      key="$(sed -n 's/^magpie:[[:space:]]*//p' /run/agenix/omp-keys)"
      install -m 600 /dev/null "${envFile}"
      if [ -n "$key" ]; then
        printf 'HINDSIGHT_API_LLM_API_KEY=%s\n' "$key" > "${envFile}"
      fi
    '';
  };

  # 防火墙当前默认关闭；先声明端口，将来打开时无需补
  networking.firewall.allowedTCPPorts = [
    8888
    9999
  ];
}
