-- TaiL top-bar widget: turquoise clock glyph + compact today summary.
-- Hover tooltip shows today's top app usage ranking + focus ratio + Magpie Token summary.
-- Left click opens/focuses the native TaiL dashboard (`tailctl open`).
-- Right click refreshes immediately.

local TURQUOISE = "#4ECDC4"
local TURQUOISE_DIM = "#81E6D9"
local pending = false

local function formatDuration(secs)
    local s = math.max(0, math.floor(tonumber(secs) or 0))
    local h = math.floor(s / 3600)
    local m = math.floor((s % 3600) / 60)
    local r = s % 60
    if h > 0 then
        return string.format("%dh %02dm", h, m)
    elseif m > 0 then
        return string.format("%dm %02ds", m, r)
    end
    return string.format("%ds", r)
end

local function formatCompact(secs)
    local s = math.max(0, math.floor(tonumber(secs) or 0))
    local h = math.floor(s / 3600)
    local m = math.floor((s % 3600) / 60)
    if h > 0 then
        return string.format("%dh%02dm", h, m)
    end
    return string.format("%dm", m)
end

local function formatTokens(n)
    local v = tonumber(n) or 0
    if v >= 1e9 then
        return string.format("%.2fB", v / 1e9)
    elseif v >= 1e6 then
        return string.format("%.2fM", v / 1e6)
    elseif v >= 1e3 then
        return string.format("%.1fK", v / 1e3)
    end
    return tostring(math.floor(v))
end

local function makeBar(ratio)
    local width = 8
    local filled = math.max(1, math.min(width, math.floor(ratio * width + 0.5)))
    return string.rep("█", filled) .. string.rep("░", width - filled)
end

local function padName(name, limit)
    local len = utf8.len(name)
    if len == nil then
        return name
    end
    if len > limit then
        return string.sub(name, 1, utf8.offset(name, limit) - 1) .. "…"
    end
    return name
end

local FIND_BIN = table.concat({
    'if [ -x "$HOME/.local/bin/tailctl" ]; then BIN="$HOME/.local/bin/tailctl";',
    'elif [ -x "$HOME/work/tail/target/release/tailctl" ]; then BIN="$HOME/work/tail/target/release/tailctl";',
    'elif command -v tailctl >/dev/null 2>&1; then BIN="$(command -v tailctl)";',
    'else exit 127; fi;',
}, " ")

local function applySummary(data)
    if type(data) ~= "table" then
        return
    end
    local active = tonumber(data.active_seconds) or 0
    local idle = tonumber(data.idle_seconds) or 0
    local total = active + idle
    local focusPct = if total > 0 then math.floor((active / total) * 100 + 0.5) else 0

    local awOnline = type(data.aw) == "table" and data.aw.server_online == true
    local awTag = if awOnline then "● AW 在线" else "○ AW 离线"
    local watcherCount = if type(data.aw) == "table" and type(data.aw.watchers) == "table" then #data.aw.watchers else 0

    local lines = {
        string.format("TaiL · %s  %s (%d 插件)", tostring(data.date or "今日"), awTag, watcherCount),
        string.format("活跃 %s  ·  专注 %d%%  ·  空闲 %s", formatDuration(active), focusPct, formatDuration(idle)),
    }

    if data.tokens_available then
        lines[#lines + 1] = string.format(
            "Token %s (%d req)",
            formatTokens(data.tokens_today),
            tonumber(data.requests_today) or 0
        )
    end

    if type(data.top_apps) == "table" and #data.top_apps > 0 then
        lines[#lines + 1] = ""
        local maxSec = math.max(tonumber(data.top_apps[1].seconds) or 1, 1)
        for i, item in ipairs(data.top_apps) do
            if i > 6 then
                break
            end
            local sec = tonumber(item.seconds) or 0
            local pct = if active > 0 then math.floor((sec / active) * 100 + 0.5) else 0
            local name = padName(tostring(item.name or item.app or "?"), 14)
            lines[#lines + 1] = string.format(
                "%d. %s  %s  %s (%d%%)",
                i,
                makeBar(sec / maxSec),
                formatDuration(sec),
                name,
                pct
            )
        end
    elseif type(data.top_app) == "string" and data.top_app ~= "" then
        lines[#lines + 1] = "Top: " .. data.top_app .. " (" .. formatDuration(data.top_app_seconds) .. ")"
    end

    barWidget.setGlyph("clock")
    barWidget.setGlyphColor(TURQUOISE)
    barWidget.setColor(TURQUOISE_DIM)
    barWidget.setText(formatCompact(active))
    barWidget.setTooltip(table.concat(lines, "\n"))
end

function update()
    if pending then
        return
    end
    pending = true
    local started = noctalia.runAsync({
        "sh",
        "-c",
        'curl -sf --max-time 2 http://127.0.0.1:5678/api/bar || { ' .. FIND_BIN .. ' exec "$BIN" status --json; }',
    }, function(result)
        pending = false
        if result.exitCode ~= 0 or type(result.stdout) ~= "string" or result.stdout == "" then
            barWidget.setGlyph("clock")
            barWidget.setGlyphColor(TURQUOISE)
            barWidget.setText("")
            barWidget.setTooltip("TaiL")
            return
        end
        local ok, data = pcall(noctalia.json.decode, result.stdout)
        if ok and type(data) == "table" then
            applySummary(data)
        end
    end)
    if not started then
        pending = false
    end
end

function onClick()
    noctalia.togglePanel("vitus/desktop:tail-panel")
end

function onMiddleClick()
    noctalia.runAsync({
        "sh",
        "-c",
        FIND_BIN .. ' exec "$BIN" open',
    })
end

function onRightClick()
    update()
end

noctalia.setUpdateInterval(10000)
barWidget.setGlyph("clock")
barWidget.setGlyphColor(TURQUOISE)
barWidget.setColor(TURQUOISE_DIM)
barWidget.setText("")
barWidget.setTooltip("TaiL")
update()
