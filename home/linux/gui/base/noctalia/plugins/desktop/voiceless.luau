-- Keep the bar light. Only a deliberate hover opens the interactive panel.
local client = require("./voiceless-client.luau")
local PANEL = "vitus/desktop:voiceless-preview"
local REFRESH_MS = 15000
local COLORS = { idle = "#5EC6A8", recording = "#E57373", stopping = "#E8B968" }
local pending = false
local waiting = false
local lastRefresh = 0

local function fmtCompactChars(n)
    local v = tonumber(n) or 0
    if v >= 10000 then
        return string.format("%.1fw", v / 10000)
    elseif v >= 1000 then
        return string.format("%.1fk", v / 1000)
    end
    return tostring(math.floor(v))
end

local function refresh()
    if pending then return end
    lastRefresh = noctalia.nowMs()
    pending = noctalia.runAsync({ "sh", "-c", client.find .. ' exec "$BIN" --summary-json' }, function(result)
        pending = false
        local ok, data = pcall(noctalia.json.decode, result.stdout)
        if result.exitCode ~= 0 or not ok or type(data) ~= "table" then data = {} end
        local color = COLORS[data.state] or "#949EAE"
        local chars = tonumber(data.today_chars) or 0
        barWidget.setGlyphColor(color)
        barWidget.setColor(if data.state == "idle" then "#8AD9C2" else color)
        barWidget.setText(if chars > 0 then fmtCompactChars(chars) else "")
    end)
end

local function cancelDwell()
    if waiting then
        waiting = false
        noctalia.setUpdateInterval(math.max(16, REFRESH_MS - (noctalia.nowMs() - lastRefresh)))
    end
end

function onHover(inside)
    cancelDwell()
    noctalia.state.set("voiceBar", if inside then "inside" else "outside")
    if inside and not noctalia.state.get("voicePanelOpen") then
        waiting = true
        noctalia.setUpdateInterval(500)
    end
end

function update()
    if waiting then
        cancelDwell()
        if not noctalia.state.get("voicePanelOpen") then
            noctalia.state.set("voiceOpening", true)
            noctalia.togglePanel(PANEL)
        end
    else
        noctalia.setUpdateInterval(REFRESH_MS)
        refresh()
    end
end

function onClick()
    cancelDwell()
    noctalia.state.set("voiceBar", "details")
    client.open()
end

function onMiddleClick()
    onClick()
end

function onRightClick()
    cancelDwell()
    refresh()
end

noctalia.setUpdateInterval(REFRESH_MS)
barWidget.clearTooltip()
barWidget.setGlyph("microphone")
refresh()
