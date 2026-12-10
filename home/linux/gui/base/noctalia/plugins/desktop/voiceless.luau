-- Voiceless top-bar widget: soft-sage mic glyph + compact today char count.
-- Hover tooltip: clean, non-wrapping summary + 7-day sparkline.
-- Left click: toggles the attached Voiceless donut/scroll panel.
-- Middle click: opens the full native GPUI Voiceless dashboard.
-- Right click: refreshes immediately.

local SAGE = "#5EC6A8"
local SAGE_DIM = "#8AD9C2"
local CORAL = "#E57373"
local AMBER = "#E8B968"
local MUTED = "#949EAE"
local pending = false

local SPARK_GLYPHS = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }

local FIND_BIN = table.concat({
    'if [ -x "$HOME/.local/bin/voiceless-ui" ]; then BIN="$HOME/.local/bin/voiceless-ui";',
    'elif [ -x "$HOME/work/voiceless/voiceless-ui/target/release/voiceless-ui" ]; then BIN="$HOME/work/voiceless/voiceless-ui/target/release/voiceless-ui";',
    'else exit 127; fi;',
}, " ")

local function fmtNum(n)
    local v = math.floor(tonumber(n) or 0)
    local s = tostring(v)
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then
        out = out:sub(2)
    end
    return out
end

local function fmtCompactChars(n)
    local v = tonumber(n) or 0
    if v >= 10000 then
        return string.format("%.1fw", v / 10000)
    elseif v >= 1000 then
        return string.format("%.1fk", v / 1000)
    end
    return tostring(math.floor(v))
end

local function fmtDuration(secs)
    local s = math.max(0, math.floor(tonumber(secs) or 0))
    local h = math.floor(s / 3600)
    local m = math.floor((s % 3600) / 60)
    local r = s % 60
    if h > 0 then
        return string.format("%d:%02d:%02d", h, m, r)
    end
    return string.format("%d:%02d", m, r)
end

local function makeSparkline(arr)
    if type(arr) ~= "table" or #arr == 0 then
        return "·······"
    end
    local mx = 1
    for _, v in ipairs(arr) do
        local n = tonumber(v) or 0
        if n > mx then
            mx = n
        end
    end
    local out = {}
    for _, v in ipairs(arr) do
        local n = tonumber(v) or 0
        if n <= 0 then
            out[#out + 1] = "·"
        else
            local idx = math.max(1, math.min(8, math.floor((n / mx) * 7 + 1.5)))
            out[#out + 1] = SPARK_GLYPHS[idx]
        end
    end
    return table.concat(out, "")
end

local function applySummary(data)
    if type(data) ~= "table" then
        return
    end
    local state = tostring(data.state or "down")
    local todayChars = tonumber(data.today_chars) or 0
    local todayRecs = tonumber(data.today_recs) or 0
    local todayDur = tonumber(data.today_dur) or 0
    local totalChars = tonumber(data.total_chars) or 0
    local manualToday = tonumber(data.manual_today_chars) or 0
    local voiceSharePct = tonumber(data.voice_share_pct) or 0
    local streak = tonumber(data.streak) or 0
    local stateLabel = "离线"
    local glyphColor = MUTED
    local textColor = MUTED
    if state == "idle" then
        stateLabel = "就绪"
        glyphColor = SAGE
        textColor = SAGE_DIM
    elseif state == "recording" then
        stateLabel = "聆听中"
        glyphColor = CORAL
        textColor = CORAL
    elseif state == "stopping" then
        stateLabel = "识别中"
        glyphColor = AMBER
        textColor = AMBER
    end

    -- Compact, balanced lines (<= 22 chars) so Noctalia's tooltip never wraps mid-word.
    local lines = {
        string.format("Voiceless · %s", stateLabel),
        string.format("语音 %s 字 · %d 次 · %s", fmtNum(todayChars), todayRecs, fmtDuration(todayDur)),
    }
    if manualToday > 0 then
        lines[#lines + 1] = string.format("手动 %s 字 · 语音占比 %d%%", fmtNum(manualToday), voiceSharePct)
    end
    lines[#lines + 1] = string.format("近 7 天  %s", makeSparkline(data.spark7))
    lines[#lines + 1] = string.format("连续 %d 天 · 累计 %s 字", streak, fmtNum(totalChars))
    if type(data.providers) == "table" and #data.providers > 0 then
        local parts = {}
        for i, item in ipairs(data.providers) do
            if i > 2 then
                break
            end
            parts[#parts + 1] = string.format("%s %d%%", tostring(item.label or item.id or "?"), tonumber(item.pct) or 0)
        end
        if #parts > 0 then
            lines[#lines + 1] = table.concat(parts, "  ·  ")
        end
    end

    barWidget.setGlyph("microphone")
    barWidget.setGlyphColor(glyphColor)
    barWidget.setColor(textColor)
    barWidget.setText(if todayChars > 0 then fmtCompactChars(todayChars) else "")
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
        FIND_BIN .. ' exec "$BIN" --summary-json',
    }, function(result)
        pending = false
        if result.exitCode ~= 0 or type(result.stdout) ~= "string" or result.stdout == "" then
            barWidget.setGlyph("microphone")
            barWidget.setGlyphColor(MUTED)
            barWidget.setText("")
            barWidget.setTooltip("Voiceless")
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
    noctalia.togglePanel("vitus/desktop:voiceless-panel")
end

function onMiddleClick()
    noctalia.runAsync({
        "sh",
        "-c",
        FIND_BIN .. ' if pgrep -x voiceless-ui >/dev/null 2>&1; then pkill -x voiceless-ui; else setsid -f "$BIN" >/dev/null 2>&1; fi',
    })
end

function onRightClick()
    update()
end

noctalia.setUpdateInterval(15000)
barWidget.setGlyph("microphone")
barWidget.setGlyphColor(SAGE)
barWidget.setColor(SAGE_DIM)
barWidget.setText("")
barWidget.setTooltip("Voiceless")
update()
