import { homedir } from "node:os"

const [agy, ...args] = process.argv.slice(2)
const aliases = new Map([
  ["astra", "codex/gpt-6.3-astra"],
  ["glm-5.4", "auto/glm-5.4"],
])
const permission = "--dangerously-skip-permissions"
const isPermission = (arg) => arg === permission || arg.startsWith(`${permission}=`)
const command = args.find((arg) => !isPermission(arg))
if (["--version", "--help", "-h", "help"].includes(command)) {
  process.exit(Bun.spawnSync([agy, ...args], { stdout: "inherit", stderr: "inherit" }).exitCode)
}
if (
  args.some((arg) => /^--?(settings|remote-agent)(=|$)/.test(arg)) ||
  process.env.AGY_LLM_GATEWAY_URL
) {
  console.error("agy-astra manages its own Magpie gateway. Use agy for other providers.")
  process.exit(2)
}
const modelFlag = /^--?model(=|$)/
const modelIndex = args.findIndex((arg) => modelFlag.test(arg))
let requested = "astra"
if (modelIndex >= 0) {
  const flag = args[modelIndex]
  const eq = flag.indexOf("=")
  requested = eq < 0 ? args[modelIndex + 1] : flag.slice(eq + 1)
  args.splice(modelIndex, eq < 0 ? 2 : 1)
  if (!requested || requested.startsWith("-") || args.some((arg) => modelFlag.test(arg))) {
    console.error("Specify one --model ID. Run agy-astra models to list available IDs.")
    process.exit(2)
  }
}
if (!args.some(isPermission)) args.unshift(permission)

const { magpie } = Bun.YAML.parse(
  await Bun.file(`${homedir()}/.omp/agent/models.yml`).text()
).providers
const gateway = new URL(magpie.baseUrl)
if (
  !["http:", "https:"].includes(gateway.protocol) ||
  gateway.pathname !== "/v1" ||
  !magpie.apiKey
) {
  throw new Error("Expected an OMP Magpie /v1 endpoint and API key")
}

async function discoverModels() {
  const response = await fetch(new URL("/v1/models", gateway), {
    headers: { Authorization: `Bearer ${magpie.apiKey}` },
    redirect: "error",
    signal: AbortSignal.timeout(5000),
  })
  if (!response.ok) throw new Error(`HTTP ${response.status}`)
  const catalog = await response.json()
  if (!Array.isArray(catalog?.data)) throw new Error("Invalid Magpie model catalog")

  // ID 同时用于逗号分隔的模型列表和 Gemini 请求路径。
  const ids = new Set()
  for (const entry of catalog.data) {
    const id = entry?.id
    if (typeof id !== "string" || !/^[\w@.+:~-]+(?:\/[\w@.+:~-]+)*$/.test(id)) continue
    if (id.split("/").some((part) => part === "." || part === "..")) continue
    ids.add(id)
  }
  if (!ids.size) throw new Error("Magpie returned no usable model IDs")
  return [...ids]
}

// 登录时网络可能还没就绪。仅自动恢复时等待连接，避免重放会话请求。
const restoring = process.env.AGY_TERN_RESTORE === "1"
delete process.env.AGY_TERN_RESTORE
async function loadCatalog() {
  const deadline = Date.now() + 30000
  for (;;) {
    try {
      return await discoverModels()
    } catch (error) {
      if (!restoring || Date.now() >= deadline || !(error.code || error.name === "TimeoutError")) {
        throw error
      }
      await Bun.sleep(2000)
    }
  }
}

const modelIds = await loadCatalog().catch((error) => {
  console.error(`agy-astra: Cannot load Magpie /v1/models (${error.message})`)
  process.exit(1)
})
// 系统策略会覆盖环境变量里的模型列表。部署前从同一份已校验的目录生成 Nix 输入。
if (command === "--export-model-ids") {
  console.log(JSON.stringify(modelIds.sort(), null, 2))
  process.exit(0)
}
const policy = Bun.file("/etc/antigravity/admin_settings.json")
if (await policy.exists()) {
  const configured = new Set((await policy.json()).models.list.map((entry) => entry.modelId))
  if (configured.size !== modelIds.length || modelIds.some((id) => !configured.has(id))) {
    console.error(
      "agy-astra: Magpie catalog changed. Refresh hosts/_shared/agy-models.json and redeploy."
    )
  }
}
// 即使默认路由已关闭，也能先列目录再显式选择其他模型。
if (command !== "models" || modelIndex >= 0) {
  const model = aliases.get(requested) ?? requested
  if (!modelIds.includes(model)) {
    console.error(
      `Magpie model ${model} is unavailable. Run agy-astra models and choose --model ID.`
    )
    process.exit(2)
  }
  if (model === "auto/glm-5.4") {
    process.env.AGY_CLI_AUTO_COMPACT_OVERRIDE = "1000000"
  }
  args.unshift("--model", model)
}

const token = crypto.randomUUID()
const paths = new Set(
  modelIds.flatMap((id) =>
    ["generateContent", "streamGenerateContent", "countTokens"].map(
      (method) => `/v1beta/models/${id}:${method}`
    )
  )
)

// Gemini 的 protobuf 会把 int64 限制写成字符串，JSON Schema 校验要求数字。
function normalizeLimits(schema) {
  if (!schema || typeof schema !== "object") return
  for (const [key, value] of Object.entries(schema)) {
    if (
      /^(min|max)(Length|Items|Properties)$/.test(key) &&
      typeof value === "string" &&
      /^\d+$/.test(value)
    ) {
      schema[key] = Number(value)
    } else if (typeof value === "object") {
      normalizeLimits(value)
    }
  }
}

// agy 和子进程只拿到本次会话的临时令牌。
const relay = Bun.serve({
  hostname: "127.0.0.1",
  port: 0,
  idleTimeout: 0,
  async fetch(request) {
    if (request.headers.get("authorization") !== `Bearer ${token}`)
      return new Response(null, { status: 403 })
    const url = new URL(request.url)
    if (request.method !== "POST" || !paths.has(url.pathname)) {
      return Response.json(
        { error: { code: 400, message: "Unsupported Magpie model or method." } },
        { status: 400 }
      )
    }
    const target = new URL(url.pathname, gateway.origin)
    if (url.searchParams.get("alt") === "sse") target.search = "?alt=sse"
    const body = await request.json()
    for (const tool of body.tools ?? []) {
      for (const fn of tool.functionDeclarations ?? []) normalizeLimits(fn.parameters)
    }
    return fetch(target, {
      method: "POST",
      redirect: "error",
      signal: request.signal,
      headers: { "Content-Type": "application/json", "x-goog-api-key": magpie.apiKey },
      body: JSON.stringify(body),
    })
  },
})
const child = Bun.spawn([agy, ...args], {
  env: {
    ...process.env,
    AGY_LLM_GATEWAY_URL: relay.url.origin,
    AGY_LLM_GATEWAY_API_KEY: token,
    AGY_LLM_GATEWAY_MODELS: modelIds.join(","),
  },
  stdin: "inherit",
  stdout: "inherit",
  stderr: "inherit",
})
for (const sig of ["SIGTERM", "SIGHUP"]) process.on(sig, () => child.kill(sig))
// 前台进程组都能收到 Ctrl+C，由 agy 处理本轮取消。
process.on("SIGINT", () => {})
process.exitCode = await child.exited
relay.stop(true)
