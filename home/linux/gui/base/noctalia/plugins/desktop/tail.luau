local client = require("./tail-client.luau")
local view = require("./panel-ui.luau")
local REFRESH_MS = 10000
local pending = false
local dwell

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
    barWidget.setGlyphColor(view.primary)
    barWidget.setColor(view.accent)
    if dwell then dwell.markRefresh() end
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

-- Only opening the panel needs a dwell; the quota service reads the hover state immediately.
dwell = view.createBarDwell({
    refreshMs = REFRESH_MS,
    visibleKey = "tail.visible",
    onOpen = function() noctalia.togglePanel("vitus/desktop:tail-panel") end,
    onRefresh = refresh,
})

function onHover(inside)
    noctalia.state.set("tail.hover", if inside then "bar" else "away")
    dwell.onHover(inside)
end

function update()
    dwell.update()
end

function onClick()
    dwell.cancel()
    noctalia.state.set("tail.hover", "details")
    client.open()
end

function onMiddleClick()
    onClick()
end

function onRightClick()
    dwell.cancel()
    refresh()
end

noctalia.state.watch("tail.refresh", refresh)
noctalia.setUpdateInterval(REFRESH_MS)
barWidget.setGlyphColor(view.primary)
barWidget.setColor(view.accent)
barWidget.clearTooltip()
barWidget.setGlyph("clock")
barWidget.setText("")
refresh()
