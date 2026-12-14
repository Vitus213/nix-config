local client = require("./tail-client.luau")
local colors = { "#4ECDC4", "#67B8E3", "#9A98EB", "#68CFA5", "#E8BC72", "#E289AE" }
local muted = "on_surface_variant"
local donutPath = noctalia.pluginDataDir() .. "/tail-donut.png"
local visible, inside, loading = false, false, false
local closeAt, chartDate = nil, nil
local revision = 0

-- Keep the preview alive across the gap between the bar and the panel.
local function scheduleClose()
    local leaving = visible and not inside and noctalia.state.get("tail.hover") ~= "bar"
    closeAt = if leaving then noctalia.nowMs() + 300 else nil
    panel.setNeedsFrameTick(leaving)
end

function onFrameTick()
    if closeAt and noctalia.nowMs() >= closeAt then
        closeAt = nil
        panel.setNeedsFrameTick(false)
        panel.close()
    end
end

local function hover(state)
    inside = state == "true"
    scheduleClose()
end

noctalia.state.watch("tail.hover", function(state)
    if not visible then return end
    if state == "details" then
        panel.close()
    else
        scheduleClose()
    end
end)

local function duration(seconds)
    local n = math.max(0, math.floor(tonumber(seconds) or 0))
    if n >= 3600 then return string.format("%dh %02dm", math.floor(n / 3600), math.floor(n / 60) % 60) end
    if n >= 60 then return string.format("%dm %02ds", math.floor(n / 60), n % 60) end
    return tostring(n) .. "s"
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

local function metric(label, value, color)
    return ui.row({ gap = 8, align = "center" }, {
        ui.label({ text = label, color = muted, fontSize = 12 }),
        ui.spacer({ flexGrow = 1 }),
        ui.label({ text = value, color = color, fontSize = 14, fontWeight = "semibold" }),
    })
end

local function overview(data, active)
    local idle = tonumber(data.idle_seconds) or 0
    local ratio = if active + idle > 0 then active / (active + idle) else 0
    local chart = if chartDate and chartDate == data.date then ui.image({
        key = "donut-" .. tostring(revision), path = donutPath, width = 116, height = 116,
    }) else ui.column({ width = 116, height = 116, gap = 4, align = "center", justify = "center" }, {
        ui.label({ text = duration(active), fontSize = 19, fontWeight = "bold", color = colors[1] }),
        ui.label({ text = "今日活跃", fontSize = 12, color = muted }),
    })
    local stats = {
        metric("活跃占比", string.format("%.0f%%", ratio * 100), colors[1]),
        ui.progress({ progress = ratio, height = 5, radius = 3, fill = colors[1], track = "surface_container_highest" }),
        metric("空闲", duration(idle), "on_surface"),
    }
    if data.tokens_available then
        table.insert(stats, metric("Token", tokens(data.tokens_today), colors[3]))
        table.insert(stats, metric("请求", tostring(data.requests_today or 0), "on_surface"))
    end
    return ui.row({ gap = 16, paddingH = 14, paddingV = 8, radius = 18, fill = "surface_container", align = "center" }, {
        chart, ui.column({ gap = 7, flexGrow = 1, align = "stretch" }, stats),
    })
end

local function numberCell(text, width, color)
    return ui.row({ width = width, justify = "end", align = "center" }, {
        ui.label({ text = text, fontSize = 12, color = color }),
    })
end

local function ranking(data, active)
    local rows = {}
    for i, app in ipairs(data.top_apps or {}) do
        local seconds = tonumber(app.seconds) or 0
        local share = if active > 0 then seconds / active else 0
        local color = colors[i] or muted
        table.insert(rows, ui.row({
            key = "app-" .. tostring(i), height = 27, gap = 7, paddingH = 6, align = "center", onHover = hover,
        }, {
            ui.box({ width = 8, height = 8, radius = 4, fill = color }),
            ui.label({ text = tostring(app.name or app.app or "?"), fontSize = 13, fontWeight = "medium",
                maxLines = 1, maxWidth = 112, color = "on_surface", flexGrow = 1 }),
            ui.progress({ width = 60, height = 5, progress = share, radius = 3, fill = color, track = "surface_container_highest" }),
            numberCell(duration(seconds), 68, "on_surface"),
            numberCell(string.format("%.0f%%", share * 100), 36, muted),
        }))
    end
    if #rows == 0 then
        table.insert(rows, ui.label({ text = "今天暂无应用记录", fontSize = 13, color = muted }))
    end
    return ui.scroll({ key = "apps", flexGrow = 1, gap = 1, align = "stretch" }, rows)
end

local function render()
    if not visible then return end
    local data = noctalia.state.get("tail.summary")
    local aw = data and data.aw
    local online = aw and aw.server_online
    local watchers = if aw then aw.watchers or {} else {}
    local live = 0
    for _, watcher in ipairs(watchers) do
        if watcher.state == "online" then live += 1 end
    end
    local health = if online then string.format("AW 在线 · 采集器 %d/%d", live, #watchers) else "AW 离线"
    local children = {
        ui.row({ gap = 7, align = "center" }, {
            ui.glyph({ name = "clock", size = 18, color = colors[1] }),
            ui.label({ text = "TaiL", fontSize = 15, fontWeight = "bold", color = "on_surface" }),
            ui.label({ text = if data then tostring(data.date or "") else "", fontSize = 12, color = muted }),
            ui.spacer({ flexGrow = 1 }),
            ui.button({ key = "refresh", glyph = "refresh", controlSize = "sm", onHover = hover,
                onClick = function() noctalia.state.set("tail.refresh", noctalia.nowMs()) end }),
            ui.button({ key = "details", text = "详情", glyph = "external-link", variant = "primary",
                controlSize = "sm", onHover = hover, onClick = details }),
        }),
    }
    if data then
        local active = tonumber(data.active_seconds) or 0
        table.insert(children, overview(data, active))
        table.insert(children, ui.row({ gap = 6, align = "center", paddingH = 6 }, {
            ui.label({ text = "应用时长", fontSize = 13, fontWeight = "semibold", color = "on_surface" }),
            ui.spacer({ flexGrow = 1 }),
            ui.box({ width = 6, height = 6, radius = 3, fill = if online then colors[4] else colors[5] }),
            ui.label({ text = health, fontSize = 11, color = muted }),
        }))
        table.insert(children, ranking(data, active))
    else
        table.insert(children, ui.label({ text = if data == false then "暂时无法读取活动，点击刷新重试" else "正在读取活动…",
            fontSize = 13, color = muted }))
    end
    panel.render(ui.column({ key = "tail-preview", gap = 7, paddingH = 12, paddingV = 9,
        radius = 20, fill = "surface_container_low", flexGrow = 1, align = "stretch", onHover = hover }, children))
end

local function refreshChart()
    if not visible then return end
    render()
    local data = noctalia.state.get("tail.summary")
    if not data or loading then return end
    loading = true
    local started = noctalia.runAsync(client.command("donut", "--out", donutPath, "--size", "116"), function(result)
        loading = false
        chartDate = if result.exitCode == 0 then data.date else nil
        revision += 1
        render()
    end)
    if not started then loading = false end
end

noctalia.state.watch("tail.summary", refreshChart)

function onOpen()
    visible = true
    inside = false
    noctalia.state.set("tail.visible", true)
    scheduleClose()
    refreshChart()
end

function onClose()
    visible = false
    inside = false
    noctalia.state.set("tail.visible", false)
    scheduleClose()
end
