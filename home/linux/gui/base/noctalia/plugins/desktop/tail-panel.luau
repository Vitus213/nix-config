local client = require("./tail-client.luau")
local quota = require("./tail-quota.luau")
local view = require("./tail-ui.luau")
local colors, muted = view.series, view.muted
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
    return ui.row({ height = 21, align = "center" }, {
        view.label(label, 14, muted),
        ui.spacer({ flexGrow = 1 }),
        view.label(value, 15, color, "semibold"),
    })
end

local function overview(data, active)
    local idle = tonumber(data.idle_seconds) or 0
    local ratio = if active + idle > 0 then active / (active + idle) else 0
    local chart = if chartDate and chartDate == data.date then ui.image({
        key = "donut-" .. tostring(revision), path = donutPath, width = 116, height = 116,
    }) else ui.column({ width = 116, height = 116, gap = 4, align = "center", justify = "center" }, {
        view.label(duration(active), 19, nil, "bold"),
        view.label("今日活跃", 13, muted),
    })
    local stats = {
        metric("活跃占比", string.format("%.0f%%", ratio * 100), view.accent),
        ui.progress({ progress = ratio, height = 5, radius = 3, fill = colors[1], track = view.track }),
        metric("空闲时间", duration(idle)),
    }
    if data.tokens_available then
        table.insert(stats, metric("Token", tokens(data.tokens_today)))
        table.insert(stats, metric("请求次数", tostring(data.requests_today or 0)))
    end
    return ui.row({ paddingH = 14, paddingV = 8, radius = 16, fill = "surface_container",
        align = "center", justify = "space_between" }, {
        chart, ui.column({ width = 206, gap = 6, align = "stretch" }, stats),
    })
end

local function numberCell(text, width, color)
    return ui.row({ width = width, justify = "end", align = "center" }, { view.label(text, 13, color) })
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
        ui.box({ width = 7, height = 7, radius = 4, fill = if online then colors[4] else colors[6] }),
        view.label(health, 13, muted),
    }
    local rows = {}
    for i, app in ipairs(data.top_apps or {}) do
        local seconds = tonumber(app.seconds) or 0
        local share = if active > 0 then seconds / active else 0
        local color = colors[(i - 1) % #colors + 1]
        local name = tostring(app.name or app.app or "?")
        table.insert(rows, ui.row({ key = "app-" .. tostring(i), height = 26, gap = 8, align = "center",
            onHover = hover, tooltip = name .. " · " .. duration(seconds) }, {
            ui.box({ width = 8, height = 8, radius = 4, fill = color }),
            ui.label({ text = name, fontSize = 14, fontWeight = "medium", color = "on_surface",
                maxLines = 1, maxWidth = 116, flexGrow = 1 }),
            ui.progress({ width = 70, height = 5, radius = 3, fill = color, track = view.track, progress = share }),
            numberCell(duration(seconds), 64),
            numberCell(if share > 0 and share < 0.01 then "<1%" else string.format("%.0f%%", share * 100), 38, muted),
        }))
    end
    if #rows == 0 then table.insert(rows, view.label("今天暂无应用记录", 14, muted)) end
    return view.list("apps", header, 130, rows, hover)
end

local function render()
    if not visible then return end
    local data = noctalia.state.get("tail.summary")
    local children = {
        ui.row({ height = 34, paddingH = 4, gap = 9, align = "center" }, {
            ui.glyph({ name = "clock", size = 22, color = view.accent }),
            view.label("TaiL", 19, nil, "bold"),
            view.label(if data then tostring(data.date or "") else "", 14, muted),
            ui.spacer({ flexGrow = 1 }),
            ui.row({ gap = 4, radius = 12, fill = "on_surface/0.06", align = "center" }, {
                view.action("refresh", "refresh", "刷新活动和全部额度", hover,
                    function() noctalia.state.set("tail.refresh", noctalia.nowMs()) end),
                view.action("details", "external-link", "打开 TaiL 看板", hover, details),
            }),
        }),
    }
    local active = if data then tonumber(data.active_seconds) or 0 else 0
    if data then table.insert(children, overview(data, active)) end
    table.insert(children, quota.view(hover, render))
    if data then
        table.insert(children, ranking(data, active))
    else
        table.insert(children, view.label(if data == false then "暂时无法读取活动，点击刷新重试" else "正在读取活动…", 14, muted))
    end
    panel.render(ui.column({ key = "tail-preview", gap = 8, paddingH = 12, paddingV = 8,
        radius = 20, fill = "surface_container_low", flexGrow = 1, align = "stretch", onHover = hover }, children))
end

local function refreshChart()
    if not visible then return end
    noctalia.state.set("tail.quotaCheck", noctalia.nowMs())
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
noctalia.state.watch("tail.quota", render)

function onOpen()
    visible = true
    inside = false
    noctalia.state.set("tail.visible", true)
    scheduleClose()
    refreshChart()
end

function onClose()
    visible = false
    quota.closeDetails()
    inside = false
    noctalia.state.set("tail.visible", false)
    scheduleClose()
end
