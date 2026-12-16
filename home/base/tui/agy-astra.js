import { homedir } from "node:os"

const [agy, ...args] = process.argv.slice(2)
const models = new Map([
  ["astra", "codex/gpt-6.3-astra"],
  ["glm-5.4", "auto/glm-5.4"],
])
const modelIds = [...models.values()]
if (
  args.some((arg) => /^--?(settings|remote-agent)(=|$)/.test(arg)) ||
  process.env.AGY_LLM_GATEWAY_URL
) {
  console.error("agy-astra manages its own Magpie gateway. Use agy for other providers.")
  process.exit(2)
}
const modelIndex = args.findIndex((arg) => /^--?model(=|$)/.test(arg))
const inline = args[modelIndex]?.includes("=")
const requested =
  modelIndex < 0 ? "astra" : inline ? args[modelIndex].split("=")[1] : args[modelIndex + 1]
const model = models.get(requested) ?? requested
if (modelIndex >= 0) args.splice(modelIndex, inline ? 1 : 2)
if (!modelIds.includes(model) || args.some((arg) => /^--?model(=|$)/.test(arg))) {
  console.error("Choose --model astra or --model glm-5.4")
  process.exit(2)
}
const permission = "--dangerously-skip-permissions"
if (!args.some((arg) => arg === permission || arg.startsWith(`${permission}=`)))
  args.unshift(permission)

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
        { error: { code: 400, message: "Choose Astra or GLM 5.4." } },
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
const child = Bun.spawn([agy, "--model", model, ...args], {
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
