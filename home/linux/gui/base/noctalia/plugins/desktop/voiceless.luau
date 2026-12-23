-- Keep the bar light. Only a deliberate hover opens the interactive panel.
local view = require("./panel-ui.luau")
local client = require("./voiceless-client.luau")
local PANEL = "vitus/desktop:voiceless-preview"
local REFRESH_MS = 15000
local pending = false
local dwell

local function fmtCompactChars(n)
    local v = tonumber(n) or 0
    if v >= 10000 then
        return string.format("%.1fw", v / 10000)
    elseif v >= 1000 then
        return string.format("%.1fk", v / 1000)
    end
    return tostring(math.floor(v))
end

local function applySummary(data)
    local record = if type(data) == "table" then data else {}
    local color = if record.state == "recording" then view.danger
        elseif record.state == "stopping" then view.warning
        elseif record.state == "idle" then view.primary else view.offline
    barWidget.setGlyphColor(color)
    barWidget.setColor(if record.state == "idle" then view.accent else color)
    local chars = tonumber(record.today_chars) or 0
    barWidget.setText(if chars > 0 then fmtCompactChars(chars) else "")
end

local function refresh()
    if pending then return end
    pending = true
    if dwell then dwell.markRefresh() end
    local started = noctalia.runAsync({ "sh", "-c", client.find .. ' exec "$BIN" --summary-json' }, function(result)
        pending = false
        local ok, data = pcall(noctalia.json.decode, result.stdout)
        if result.exitCode ~= 0 or not ok or type(data) ~= "table" then
            data = false
        end
        -- The panel reads this on open, so it renders without a blank frame.
        noctalia.state.set("voiceless.summary", data)
        applySummary(data)
    end)
    if not started then
        pending = false
        noctalia.state.set("voiceless.summary", false)
        applySummary(false)
    end
end

dwell = view.createBarDwell({
    refreshMs = REFRESH_MS,
    visibleKey = "voiceless.visible",
    onOpen = function()
        noctalia.state.set("voiceless.opening", true)
        noctalia.togglePanel(PANEL)
    end,
    onRefresh = refresh,
    onIdle = function()
        noctalia.setUpdateInterval(REFRESH_MS)
        refresh()
    end,
    onResume = function(lastRefresh)
        noctalia.setUpdateInterval(math.max(16, REFRESH_MS - (noctalia.nowMs() - lastRefresh)))
    end,
})

function onHover(inside)
    noctalia.state.set("voiceless.hover", if inside then "bar" else "away")
    dwell.onHover(inside)
end

function update()
    dwell.update()
end

function onClick()
    dwell.cancel()
    noctalia.state.set("voiceless.hover", "details")
    client.open()
end

function onMiddleClick()
    onClick()
end

function onRightClick()
    dwell.cancel()
    refresh()
end

noctalia.state.watch("voiceless.summary", applySummary)
noctalia.state.watch("voiceless.refresh", refresh)
noctalia.setUpdateInterval(REFRESH_MS)
barWidget.clearTooltip()
barWidget.setGlyph("microphone")
refresh()
