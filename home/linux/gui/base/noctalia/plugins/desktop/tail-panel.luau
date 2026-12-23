local client = require("./tail-client.luau")
local quota = require("./tail-quota.luau")
local view = require("./panel-ui.luau")
local donutPath = view.runtimeDir() .. "/tail-donut.png"
local loading = false
local chartDate = nil
local lastDonutFp = nil
local revision = 0
local visible = false

-- Keep the preview alive across the gap between the bar and the panel.
local grace = view.createHoverGrace({
    hoverKey = "tail.hover",
    canDismiss = function(state) return state == "details" end,
})
local hover = grace.hover

function onFrameTick()
    grace.onFrameTick()
end

local function tokens(n)
    local v = tonumber(n) or 0
    if v >= 1e9 then return string.format("%.2fB", v / 1e9) end
    if v >= 1e6 then return string.format("%.2fM", v / 1e6) end
    if v >= 1e3 then return string.format("%.1fK", v / 1e3) end
    return tostring(math.floor(v))
end

local function details()
    panel.close()
    client.open()
end

local function overview(data, active)
    local idle = tonumber(data.idle_seconds) or 0
    local ratio = if active + idle > 0 then active / (active + idle) else 0
    local chart = if chartDate and chartDate == data.date and noctalia.fileExists(donutPath) then ui.image({
        key = "donut-" .. tostring(revision), path = donutPath, width = 116, height = 116,
    }) else nil
    local stats = {
        view.metric("活跃占比", string.format("%.0f%%", ratio * 100), view.accent),
        view.progress(ratio, view.series[1]),
        view.metric("空闲时间", view.fmtDuration(idle)),
    }
    if data.tokens_available then
        table.insert(stats, view.metric("Token", tokens(data.tokens_today)))
        table.insert(stats, view.metric("请求次数", tostring(data.requests_today or 0)))
    else
        -- Balance the right column beside the 116 px donut.
        table.insert(stats, view.metric("今日活跃", view.fmtDuration(active)))
        table.insert(stats, view.metric("应用数量", tostring(#(data.top_apps or {})) .. " 个"))
    end
    return view.hero(chart, stats, view.fmtDuration(active), "今日活跃")
end

local function ranking(data, active)
    local aw = data.aw
    local online = aw and aw.server_online
    local watchers = if aw then aw.watchers or {} else {}
    local live = 0
    for _, watcher in ipairs(watchers) do
        if watcher.state == "online" then live += 1 end
    end
    local health = if online then string.format("AW 在线 · 采集器 %d/%d", live, #watchers) else "AW 离线"
    local header = {
        view.heading("apps", "应用时长"),
        ui.spacer({ flexGrow = 1 }),
        ui.box({ width = 7, height = 7, radius = 4, fill = if online then view.ok else view.offline }),
        view.label(health, 13, view.muted),
    }
    local series = view.series
    local rows = {}
    for i, app in ipairs(data.top_apps or {}) do
        local seconds = tonumber(app.seconds) or 0
        local share = if active > 0 then seconds / active else 0
        local name = tostring(app.name or app.app or "?")
        table.insert(rows, view.rankRow({
            key = "app-" .. tostring(i),
            color = series[(i - 1) % #series + 1],
            name = name,
            progress = share,
            value = view.fmtDuration(seconds),
            percent = if share > 0 and share < 0.01 then "<1%" else string.format("%.0f%%", share * 100),
            onHover = hover,
            tooltip = name .. " · " .. view.fmtDuration(seconds),
        }))
    end
    if #rows == 0 then table.insert(rows, view.label("今天暂无应用记录", 14, view.muted)) end
    -- 5 rows: the donut keeps the hero at 132 px, and 182 px would overflow the 622 px panel.
    return view.list("apps", header, 130, rows, hover)
end

local function render()
    if not visible then return end
    local data = noctalia.state.get("tail.summary")
    local children = {
        view.header("clock", "TaiL", if data then tostring(data.date or "") else "", {
            view.action("refresh", "refresh", "刷新活动和全部额度", hover,
                function() noctalia.state.set("tail.refresh", noctalia.nowMs()) end),
            view.action("details", "external-link", "打开 TaiL 看板", hover, details),
        }),
    }
    local active = if data then tonumber(data.active_seconds) or 0 else 0
    if data then table.insert(children, overview(data, active)) end
    table.insert(children, quota.view(hover, render))
    if data then
        table.insert(children, ranking(data, active))
    else
        table.insert(children, view.label(if data == false then "暂时无法读取活动，点击刷新重试" else "正在读取活动…", 14, view.muted))
    end
    panel.render(view.root("tail-preview", hover, children))
end

local function chartFingerprint(data, active)
    local names = {}
    for i, app in ipairs(data.top_apps or {}) do
        if i > 6 then break end
        table.insert(names, tostring(app.name or app.app or "?") .. ":" .. tostring(math.floor((tonumber(app.seconds) or 0) / 15)))
    end
    return table.concat({ tostring(data.date), tostring(math.floor(active / 15)), table.concat(names, "|"), view.seriesCsv }, "/")
end

local function refreshChart()
    if not visible then return end
    noctalia.state.set("tail.quotaCheck", noctalia.nowMs())
    render()
    local data = noctalia.state.get("tail.summary")
    if not data or loading then return end
    local fp = chartFingerprint(data, tonumber(data.active_seconds) or 0)
    if fp == lastDonutFp and chartDate == data.date and noctalia.fileExists(donutPath) then return end
    loading = true
    local started = noctalia.runAsync(client.command("donut", "--out", donutPath, "--size", "116", "--no-labels",
        "--series", view.seriesCsv), function(result)
        loading = false
        if result.exitCode == 0 then
            chartDate = data.date
            lastDonutFp = fp
            revision += 1
        elseif not (chartDate ~= nil and noctalia.fileExists(donutPath)) then
            -- Keep the previous valid chart on a transient failure; no flicker.
            chartDate = nil
        end
        render()
    end)
    if not started then loading = false end
end

noctalia.state.watch("tail.summary", refreshChart)
noctalia.state.watch("tail.quota", render)

function onOpen()
    visible = true
    grace.setVisible(true)
    noctalia.state.set("tail.visible", true)
    refreshChart()
end

function onClose()
    visible = false
    quota.closeDetails()
    grace.setVisible(false)
    noctalia.state.set("tail.visible", false)
end

function onKey(chord, pressed)
    if not pressed then return end
    local lower = tostring(chord or ""):lower()
    if lower == "escape" then
        panel.close()
    elseif lower == "r" then
        noctalia.state.set("tail.refresh", noctalia.nowMs())
    elseif lower == "return" then
        details()
    end
end
