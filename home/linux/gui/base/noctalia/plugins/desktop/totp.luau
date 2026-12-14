-- Compact lock icon on the top bar; hover opens the scrollable 2FA panel.
-- Shows a brief green check glyph on the bar after copying/pasting instead of a toast popup.

local PANEL = "vitus/desktop:totp-panel"
local HOVER_MS = 160
local CHECK_MS = 1200
local IDLE_MS = 60000
local CHECK_COLOR = "#5EC6A8"
local scripts = "~/.config/noctalia/scripts/totp/"
local copyArgv = { noctalia.expandPath(scripts .. "totp-copy.sh") }
local selectArgv = { noctalia.expandPath(scripts .. "totp-select-copy.sh") }
local switchArgv = { noctalia.expandPath(scripts .. "totp-switch.sh") }
local pasteScript = noctalia.expandPath(scripts .. "totp-paste.sh")

local waiting = false
local checkUntil = nil

local function syncIcon()
    local showingCheck = checkUntil ~= nil and noctalia.nowMs() < checkUntil
    if showingCheck then
        barWidget.setGlyph("check")
        barWidget.setGlyphColor(CHECK_COLOR)
    else
        checkUntil = nil
        barWidget.setGlyph("lock")
        barWidget.setGlyphColor("primary")
    end
end

local function reschedule()
    local now = noctalia.nowMs()
    local interval = IDLE_MS
    if waiting then
        interval = math.min(interval, HOVER_MS)
    end
    if checkUntil ~= nil then
        local left = math.max(50, checkUntil - now)
        interval = math.min(interval, left)
    end
    noctalia.setUpdateInterval(interval)
end

local function showCopiedCheck()
    checkUntil = noctalia.nowMs() + CHECK_MS
    syncIcon()
    reschedule()
end

local function cancelHover()
    if waiting then
        waiting = false
        reschedule()
    end
end

noctalia.state.watch("totp.copied", function(value)
    if value then
        showCopiedCheck()
    end
end)

function onHover(inside)
    noctalia.state.set("totp.hover", if inside then "bar" else "away")
    if not inside then
        cancelHover()
    elseif not noctalia.state.get("totp.visible") then
        waiting = true
        reschedule()
    end
end

function update()
    if checkUntil ~= nil and noctalia.nowMs() >= checkUntil then
        checkUntil = nil
        syncIcon()
    end
    if waiting then
        waiting = false
        if not noctalia.state.get("totp.visible") then
            noctalia.togglePanel(PANEL)
        end
    end
    reschedule()
end

function onClick()
    cancelHover()
    noctalia.togglePanel(PANEL)
end

function onMiddleClick()
    cancelHover()
    noctalia.state.set("totp.hover", "close")
    noctalia.runAsync(selectArgv)
end

function onRightClick()
    cancelHover()
    if noctalia.state.get("totp.visible") then
        noctalia.state.set("totp.refresh", noctalia.nowMs())
    else
        noctalia.togglePanel(PANEL)
    end
end

function onIpc(event, payload)
    if event == "toggle" then
        onClick()
    elseif event == "refresh" then
        noctalia.state.set("totp.refresh", noctalia.nowMs())
    elseif event == "copied" then
        showCopiedCheck()
    elseif event == "copy" then
        noctalia.runAsync(copyArgv)
    elseif event == "select-copy" then
        onMiddleClick()
    elseif event == "switch" then
        noctalia.runAsync(switchArgv)
    elseif event == "paste" then
        local idx = tostring(payload or ""):match("^%d+$")
        if idx ~= nil then
            noctalia.runAsync({ pasteScript, idx })
        else
            noctalia.runAsync({ pasteScript })
        end
    end
end

barWidget.clearTooltip()
barWidget.setText("")
syncIcon()
reschedule()
