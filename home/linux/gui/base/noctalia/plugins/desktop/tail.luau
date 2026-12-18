local client = require("./tail-client.luau")
local REFRESH_MS = 10000
local HOVER_MS = 500
local pending = false
local previewAt = nil
local lastRefresh = 0

local function formatCompact(seconds)
    local minutes = math.floor(math.max(0, tonumber(seconds) or 0) / 60)
    if minutes >= 60 then
        return string.format("%dh%02dm", math.floor(minutes / 60), minutes % 60)
    end
    return string.format("%dm", minutes)
end

local function refresh()
    if pending then return end
    pending = true
    lastRefresh = noctalia.nowMs()
    local started = noctalia.runAsync(client.summary(), function(result)
        pending = false
        local ok, data = pcall(noctalia.json.decode, result.stdout or "")
        if result.exitCode ~= 0 or not ok or type(data) ~= "table" then
            barWidget.setText("")
            noctalia.state.set("tail.summary", false)
            return
        end
        barWidget.setText(formatCompact(data.active_seconds))
        noctalia.state.set("tail.summary", data)
    end)
    if not started then
        pending = false
        noctalia.state.set("tail.summary", false)
    end
end

local function cancelPreview()
    if previewAt then
        previewAt = nil
        noctalia.setUpdateInterval(REFRESH_MS)
    end
end

function onHover(inside)
    -- Publish entry immediately for the quota service. Only opening the panel needs a dwell.
    noctalia.state.set("tail.hover", if inside then "bar" else "away")
    if not inside then
        cancelPreview()
    elseif not noctalia.state.get("tail.visible") then
        -- Noctalia staggers the first timer tick by up to half an interval.
        previewAt = noctalia.nowMs() + HOVER_MS
        noctalia.setUpdateInterval(50)
    end
end

function update()
    if previewAt then
        if noctalia.nowMs() < previewAt then return end
        cancelPreview()
        if noctalia.nowMs() - lastRefresh >= REFRESH_MS then refresh() end
        if not noctalia.state.get("tail.visible") then
            noctalia.togglePanel("vitus/desktop:tail-panel")
        end
        return
    end
    refresh()
end

function onClick()
    cancelPreview()
    noctalia.state.set("tail.hover", "details")
    client.open()
end

function onMiddleClick()
    onClick()
end

function onRightClick()
    refresh()
end

noctalia.state.watch("tail.refresh", refresh)
noctalia.setUpdateInterval(REFRESH_MS)
barWidget.clearTooltip()
barWidget.setGlyph("clock")
barWidget.setGlyphColor("#4ECDC4")
barWidget.setColor("#81E6D9")
barWidget.setText("")
refresh()
