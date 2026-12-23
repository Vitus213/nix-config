-- This entry outlives the popup and owns one request across all bars and panels.
local client = require("./tail-client.luau")
local dir = require("./panel-ui.luau").runtimeDir()
local CACHE_MS = 60000
-- Noctalia defaults to 5s. Allow the CLI's 20s agy timeout, 2s grace and PNG writes.
local QUERY_TIMEOUT_MS = 25000
local CACHED_TIMEOUT_MS = 3000
local state = noctalia.state.get("tail.quota") or {}
if state.reset and state.reset.pending then
    state.reset.pending = false
    state.reset.blocked = true
    state.reset.at = noctalia.nowMs()
    state.reset.message = "结果未知，请核对 Magpie"
    noctalia.state.set("tail.quota", state)
elseif state.pending then
    state.pending = false
    noctalia.state.set("tail.quota", state)
end

local refresh
local queuedCodex = false
local loadingCodex = false
local cachedPending = false
local liveSeq = 0

local function hydrateCached()
    if cachedPending then return end
    cachedPending = true
    local startLiveSeq = liveSeq
    local started = noctalia.runAsync(client.command("quota", "--cached", "--rings", dir), function(result)
        cachedPending = false
        if liveSeq ~= startLiveSeq then return end
        local ok, data = pcall(noctalia.json.decode, if result and not result.timedOut and result.exitCode == 0 then result.stdout else "")
        if not ok or type(data) ~= "table" then return end
        state.snapshot = data
        if state.completedAt == nil then state.completedAt = 0 end
        if state.pending then state.failed = false end
        noctalia.state.set("tail.quota", state)
    end, CACHED_TIMEOUT_MS)
    if not started then
        cachedPending = false
    end
end

-- Receipt lifetime is independent of duplicate-submission protection.
function update()
    local action = state.reset
    if action and action.message and not action.pending and noctalia.nowMs() >= action.at + (if action.success then 3000 else 30000) then
        action.message = nil
        noctalia.state.set("tail.quota", state)
        noctalia.setUpdateInterval(60000)
    end
end

local function finish(result)
    loadingCodex = false
    state.pending = false
    state.completedAt = noctalia.nowMs()
    local ok, data = pcall(noctalia.json.decode, if result and not result.timedOut and result.exitCode == 0 then result.stdout else "")
    state.failed = not ok or type(data) ~= "table"
    if not state.failed then
        liveSeq += 1
        state.snapshot = data
    end
    if queuedCodex then
        queuedCodex = false
        refresh(true, true)
        return
    end
    noctalia.state.set("tail.quota", state)
end

refresh = function(manual, codex)
    if state.reset and state.reset.pending then return end
    if state.snapshot == nil then
        hydrateCached()
    end
    if state.pending then
        if codex and not loadingCodex then queuedCodex = true end
        return
    end
    local age = noctalia.nowMs() - (state.completedAt or 0)
    if not manual and age >= 0 and age < CACHE_MS then return end
    state.pending = true
    noctalia.state.set("tail.quota", state)
    loadingCodex = codex == true
    local command = if codex then client.command("quota", "--refresh-codex", "--rings", dir)
        else client.command("quota", "--rings", dir)
    if not noctalia.runAsync(command, finish, if codex then 38000 else QUERY_TIMEOUT_MS) then
        finish(nil)
    end
end

-- Only an explicit confirmation event may submit. Never retry a reset on timeout or on hover.
noctalia.state.watch("tail.useReset", function(request)
    if state.pending or state.failed or not state.snapshot or not state.snapshot.magpie then return end
    for _, warning in ipairs(state.snapshot.warnings or {}) do
        if string.find(warning, "Magpie", 1, true) then return end
    end
    if state.reset and (state.reset.pending or (state.reset.blocked and state.reset.target == request.target)) then return end
    local found = false
    for _, w in ipairs(state.snapshot.magpie.windows) do
        if w.id == request.id and w.codex and request.target and w.codex.reset_target == request.target then
            found = true
            break
        end
    end
    if not found or not state.completedAt or state.completedAt <= 0 or request.revision ~= state.completedAt then return end
    local reset = { id = request.id, target = request.target, pending = true, message = "正在核对并用卡…" }
    state.reset = reset
    noctalia.state.set("tail.quota", state)
    local function complete(result)
        reset.pending = false
        reset.at = noctalia.nowMs()
        reset.success = result and result.exitCode == 0 and not result.timedOut
        reset.blocked = true
        if reset.success then
            reset.message = "已重置"
        elseif not result then
            reset.message = "命令未启动，未用卡"
            reset.blocked = false
        elseif not result.timedOut and string.find(result.stderr or "", "未用卡", 1, true) then
            reset.message = "核对失败，未用卡"
            reset.blocked = false
        else
            reset.message = "结果未知，请核对 Magpie"
        end
        noctalia.setUpdateInterval(500)
        refresh(true, true)
    end
    local command = client.command("quota", "--use-codex-reset", request.target, "--confirm")
    if not noctalia.runAsync(command, complete, 45000) then complete(nil) end
end)

noctalia.state.watch("tail.hover", function(location)
    if location == "bar" then refresh(false) end
end)
noctalia.state.watch("tail.quotaCheck", function(mode)
    local codex = type(mode) == "table" and mode.codex == true
    refresh(codex or mode == "manual", codex)
end)
noctalia.state.watch("tail.refresh", function() refresh(true) end)

-- Hydrate from local disk cache immediately, then revalidate in the background.
hydrateCached()
refresh(false)
