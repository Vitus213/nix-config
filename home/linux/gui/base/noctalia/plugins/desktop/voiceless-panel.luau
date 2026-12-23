-- Voiceless attached panel: dictation controls, today summary, and recent activity.
local view = require("./panel-ui.luau")
local client = require("./voiceless-client.luau")
local donutPath = view.runtimeDir() .. "/voiceless-donut.png"
local summary = nil
local copiedKey, copiedUntil = nil, 0
local visible = false
local donutRev = 0
local loading = false
local state = nil
local paused = nil
local statusError = nil
local statusRequest = nil
local actionPending = false
local actionAfterClose = nil
local render

-- Only a preview opened from the bar hover closes when the pointer leaves it.
local grace = view.createHoverGrace({
    hoverKey = "voiceless.hover",
    canDismiss = function(value) return value == "details" end,
})
local hover = grace.hover

function onFrameTick()
    grace.onFrameTick()
end

local function fmtNum(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then
        out = out:sub(2)
    end
    return out
end

local function padText(text, limit)
    local s = tostring(text or ""):gsub("[\r\n]+", " ")
    local len = utf8.len(s)
    if len == nil or len <= limit then
        return s
    end
    local cut = utf8.offset(s, limit)
    if cut == nil then
        return s
    end
    return string.sub(s, 1, cut - 1) .. "…"
end

-- Breaks a long single-line tooltip into UTF-8 safe lines using approximate cell width.
local function wrapText(text, maxCols)
    local lines, line, cols = {}, "", 0
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local w = if #char > 1 then 2 else 1
        if cols > 0 and cols + w > maxCols then
            table.insert(lines, line)
            line, cols = char, w
        else
            line ..= char
            cols += w
        end
    end
    if line ~= "" then
        table.insert(lines, line)
    end
    return table.concat(lines, "\n")
end

local function decodeOutput(result)
    if type(result.stdout) == "string" and result.stdout ~= "" then
        local ok, data = pcall(noctalia.json.decode, result.stdout)
        if ok and type(data) == "table" then
            return data
        end
    end
    return nil
end

local function processError(result, fallback)
    if result.timedOut then
        return "命令执行超时"
    elseif type(result.stderr) == "string" and result.stderr:match("%S") then
        return result.stderr
    end
    return fallback
end

local function openFullDashboard()
    -- Mark the exit so a preview does not linger on the grace timer.
    noctalia.state.set("voiceless.hover", "details")
    client.open(panel.close)
end

local function openConsole()
    local started = noctalia.runAsync({
        "busctl", "--user", "--timeout=5s", "--json=short", "call",
        "dev.voiceless.Daemon", "/dev/voiceless/Daemon", "dev.voiceless.Daemon.Controller", "ConsoleUrl",
    }, function(result)
        local data = decodeOutput(result)
        local url = if data ~= nil and type(data.data) == "table" then data.data[1] else nil
        if result.exitCode ~= 0 then
            noctalia.notifyError("Voiceless · 控制台", processError(result, "无法查询控制台地址"))
        elseif url == "" then
            noctalia.notifyError("Voiceless · 控制台", "控制台未启用")
        elseif type(url) ~= "string" or not (url:match("^http://127%.0%.0%.1:%d+/$") or url:match("^http://%[::1%]:%d+/$")) then
            noctalia.notifyError("Voiceless · 控制台", "守护进程未返回有效的本地地址")
        elseif noctalia.commandExists("xdg-open") and noctalia.runAsync({ "xdg-open", url }) then
            panel.close()
        else
            noctalia.notifyError("Voiceless · 控制台", "无法启动默认浏览器")
        end
    end)
    if not started then
        noctalia.notifyError("Voiceless · 控制台", "无法查询控制台地址")
    end
end

local function runCtl(action, restoreFocus, onResult)
    -- A panel click takes keyboard focus. Give the compositor time to restore the input target.
    local delay = if restoreFocus then " sleep 0.15;" else ""
    local started = noctalia.runAsync({
        "sh", "-c", client.find .. delay .. ' exec "$BIN" --ctl "$1"', "voiceless-panel", action,
    }, function(result)
        local data = decodeOutput(result)
        if result.exitCode == 0 and data ~= nil and data.ok == true then
            onResult(data, nil)
        elseif data ~= nil and type(data.error) == "string" and data.error ~= "" then
            onResult(nil, data.error)
        else
            onResult(nil, processError(result, "voiceless-ui 未返回有效结果"))
        end
    end)
    if not started then
        onResult(nil, "无法启动 voiceless-ui")
    end
end

-- Dual sparkline: voice and manual share one peak, one bar per day.
local function week(data)
    local voice = data.spark7 or {}
    local manual = data.spark7_manual or {}
    local peak, voiceTotal, manualTotal = 1, 0, 0
    for i = 1, 7 do
        local v, m = tonumber(voice[i]) or 0, tonumber(manual[i]) or 0
        voiceTotal += v
        manualTotal += m
        peak = math.max(peak, v, m)
    end
    local function bar(value, color)
        local n = tonumber(value) or 0
        return ui.box({ width = if manualTotal == 0 then 8 else 5, radius = 2,
            height = math.max(2, math.floor(18 * n / peak + 0.5)), fill = if n > 0 then color else view.track })
    end
    local days = {}
    for i = 1, 7 do
        -- Without manual input one clean bar per day reads better than an empty pair.
        days[i] = if manualTotal == 0 then ui.row({ gap = 2, align = "end" }, { bar(voice[i], view.series[1]) })
            else ui.row({ gap = 2, align = "end" }, { bar(voice[i], view.series[1]), bar(manual[i], view.series[2]) })
    end
    local tip = if manualTotal == 0
        then string.format("近 7 天语音 %s 字 · 连续 %d 天", fmtNum(voiceTotal), tonumber(data.streak) or 0)
        else string.format("近 7 天语音 %s 字 · 手动 %s 字 · 连续 %d 天", fmtNum(voiceTotal), fmtNum(manualTotal),
            tonumber(data.streak) or 0)
    return ui.row({ height = 21, align = "center", tooltip = tip, onHover = hover }, {
        view.label("近 7 天", 14, view.muted),
        ui.spacer({ flexGrow = 1 }),
        ui.row({ gap = 5, height = 18, align = "end" }, days),
    })
end

local function providers(data, totalChars)
    local header = {
        view.heading("cpu", "识别引擎"),
        ui.spacer({ flexGrow = 1 }),
        view.label("累计 " .. fmtNum(totalChars) .. " 字", 13, view.muted),
    }
    local rows = {}
    for i, item in ipairs(if data ~= nil then data.providers or {} else {}) do
        local color = view.series[(i - 1) % #view.series + 1]
        local pct = tonumber(item.pct) or 0
        local count = tonumber(item.count) or 0
        local name = tostring(item.label or item.id or "?")
        table.insert(rows, view.rankRow({
            key = "prov-" .. tostring(i), color = color, name = name, progress = pct / 100,
            value = fmtNum(count) .. " 次", percent = tostring(pct) .. "%", onHover = hover,
            tooltip = name .. " · " .. fmtNum(count) .. " 次 · " .. pct .. "%",
        }))
    end
    if #rows == 0 then table.insert(rows, view.label("暂无识别记录", 14, view.muted)) end
    -- Whole-row height (2 × 26) so scroll inset clipping never shows partial rows.
    return view.list("providers", header, 52, rows, hover)
end

local function copyRecentText(rowKey, fullText)
    if fullText == "" then
        return
    end
    local started = noctalia.runAsync({ "sh", "-c", 'printf "%s" "$1" | wl-copy >/dev/null 2>&1', "voiceless-copy",
        fullText }, function(result)
        if result.exitCode ~= 0 then
            noctalia.notifyError("Voiceless · 复制", processError(result, "无法复制到剪贴板"))
            return
        end
        copiedKey, copiedUntil = rowKey, noctalia.nowMs() + 1400
        render()
    end)
    if not started then
        noctalia.notifyError("Voiceless · 复制", "无法启动 wl-copy")
    end
end

local function recent(data, todayRecs, todayDur, listHeight)
    local header = {
        view.heading("history", "最近听写"),
        ui.spacer({ flexGrow = 1 }),
        view.label(if data ~= nil
            then string.format("今日 %d 次 · %s", todayRecs, view.fmtDuration(todayDur)) else "", 13, view.muted),
    }
    local providerColors = {}
    for i, item in ipairs(if data ~= nil then data.providers or {} else {}) do
        local color = view.series[(i - 1) % #view.series + 1]
        for _, key in ipairs({ item.id, item.label }) do
            if type(key) == "string" and key ~= "" then
                providerColors[key] = color
                providerColors[string.lower(key)] = color
            end
        end
    end
    local rows = {}
    for i, rec in ipairs(if data ~= nil then data.recent or {} else {}) do
        local fullText = tostring(rec.full_text or rec.text or "")
        local text = padText(rec.text or fullText, 60)
        local meta = string.format("%s · %d 字 · %s", tostring(rec.time or ""), tonumber(rec.chars) or 0,
            tostring(rec.provider or ""))
        local provider = tostring(rec.provider or "")
        local rowKey = "rec-" .. tostring(i)
        local isCopied = copiedKey == rowKey
        table.insert(rows, ui.row({ key = rowKey, height = 44, gap = 8, align = "center",
            onHover = hover, onClick = function() copyRecentText(rowKey, fullText) end,
            tooltip = wrapText(padText(fullText, 300), 48) .. "\n" .. meta .. "\n点击复制" }, {
            ui.box({ width = 6, height = 6, radius = 3,
                fill = providerColors[provider] or providerColors[string.lower(provider)] or view.primary }),
            ui.column({ flexGrow = 1, gap = 2, justify = "center" }, {
                ui.label({ text = text, fontSize = 14, fontWeight = "medium",
                    color = if isCopied then view.ok else "on_surface", maxLines = 1 }),
                view.label(meta, 12.5, view.muted),
            }),
            ui.glyph({ name = if isCopied then "check" else "copy", size = 14,
                color = if isCopied then view.ok else "on_surface/0.35" }),
        }))
    end
    if #rows == 0 then table.insert(rows, view.label("暂无听写记录", 14, view.muted)) end
    return view.list("recent", header, listHeight, rows, hover)
end

render = function()
    if not visible then return end
    local data = if type(summary) == "table" then summary else nil
    local online = state == "idle" or state == "recording" or state == "stopping"
    local recording = state == "recording"
    local stopping = state == "stopping"
    local todayChars = if data ~= nil then (tonumber(data.today_chars) or 0) else 0
    local todayRecs = if data ~= nil then (tonumber(data.today_recs) or 0) else 0
    local todayDur = if data ~= nil then (tonumber(data.today_dur) or 0) else 0
    local totalChars = if data ~= nil then (tonumber(data.total_chars) or 0) else 0
    local manualToday = if data ~= nil then (tonumber(data.manual_today_chars) or 0) else 0
    local manualIme = if data ~= nil then (tonumber(data.manual_today_ime) or 0) else 0
    local manualDirect = if data ~= nil then (tonumber(data.manual_today_direct) or 0) else 0
    -- Today's pasted characters. Missing in an older --summary-json: then nothing is shown.
    local pasteToday = if data ~= nil then (tonumber(data.paste_today_chars) or 0) else 0
    local streak = if data ~= nil then (tonumber(data.streak) or 0) else 0
    local avgCpm = if data ~= nil then (tonumber(data.avg_cpm) or 0) else 0
    local share = if data ~= nil then (tonumber(data.voice_share_pct) or 0) / 100 else 0
    local displayState = state or (if data ~= nil and statusError == nil then data.state else nil)
    local stateLabel = if statusError ~= nil then "状态不可用" elseif displayState == nil then "连接中" else "状态未知"
    local stateColor = if statusError ~= nil then view.danger else view.warning
    local iconColor = if statusError ~= nil then view.offline else view.primary
    if displayState == "idle" then
        stateLabel, stateColor, iconColor = "就绪", view.primary, view.primary
    elseif displayState == "recording" then
        stateLabel, stateColor, iconColor = "聆听中", view.danger, view.danger
    elseif displayState == "stopping" then
        stateLabel, stateColor, iconColor = "识别中", view.warning, view.warning
    end
    if online and paused then
        stateLabel = if state == "idle" then "已暂停" else stateLabel .. " · 已暂停"
        if state == "idle" then
            stateColor, iconColor = view.warning, view.warning
        end
    end
    local backend = if data ~= nil then tostring(data.backend or "") else ""
    if backend ~= "" then
        stateLabel = stateLabel .. " · " .. backend
    end

    local children = {
        view.header("microphone", "Voiceless", if data ~= nil then tostring(data.date or "") else "", {
            view.action("refresh", "refresh", "刷新统计与状态", hover, function() refreshAll(true) end),
            view.action("details", "external-link", "打开 Voiceless 看板", hover, openFullDashboard),
        }, iconColor),
    }

    if data == nil then
        table.insert(children, view.label(
            if summary == false then "暂时无法读取统计，点击刷新重试" elseif loading then "正在读取统计…" else "暂无统计",
            14, view.muted))
    else
        local chart = if donutRev > 0 and noctalia.fileExists(donutPath)
            then ui.image({ key = "voiceless-donut-" .. tostring(donutRev), path = donutPath, width = 116, height = 116 })
            else nil
        local centerMain = if manualToday > 0 then tostring(data.voice_share_pct or 0) .. "%" else fmtNum(todayChars)
        local centerSub = if manualToday > 0 then "语音占比" else "今日字数"
        local voiceTip = string.format("今日 %d 次 · %s · 连续 %d 天", todayRecs, view.fmtDuration(todayDur), streak)
        local manualTip = string.format("输入法 %s 字 · 直出 %s 字", fmtNum(manualIme), fmtNum(manualDirect))
            .. (if pasteToday > 0 then " · 粘贴 " .. fmtNum(pasteToday) .. " 字" else "")
        local heroStats
        if manualToday > 0 then
            heroStats = {
                view.metric("语音占比", tostring(data.voice_share_pct or 0) .. "%", view.accent),
                view.progress(share, view.series[1]),
                view.metric("今日语音", fmtNum(todayChars) .. " 字", nil, voiceTip, hover),
                view.metric("手动输入", fmtNum(manualToday) .. " 字", view.series[2], manualTip, hover),
                week(data),
            }
        else
            heroStats = {
                view.metric("今日字数", fmtNum(todayChars) .. " 字", view.accent, voiceTip, hover),
                view.metric("连续听写", tostring(streak) .. " 天"),
                view.metric("平均速度", if avgCpm > 0 then tostring(avgCpm) .. " 字/分" else "—"),
                week(data),
            }
        end
        table.insert(children, view.hero(chart, heroStats, centerMain, centerSub))
    end

    -- The status row has no hover handler; the card keeps the grace timer paused while rested on.
    table.insert(children, ui.column({ paddingH = 12, paddingV = 8, radius = 16, fill = "surface_container",
        gap = 8, align = "stretch", onHover = hover }, {
        ui.row({ height = 22, gap = 8, align = "center" }, {
            ui.box({ width = 7, height = 7, radius = 4, fill = stateColor }),
            view.label(stateLabel, 13),
            ui.spacer({ flexGrow = 1 }),
            view.label(if avgCpm > 0
                then tostring(avgCpm) .. " 字/分 · " .. tostring(streak) .. " 天"
                else "累计 " .. fmtNum(totalChars) .. " 字", 13, view.muted),
        }),
        ui.row({ height = 32, gap = 4, paddingH = 4, radius = 12, fill = "on_surface/0.06", align = "center" }, {
            ui.button({ key = "dictation-btn", text = if recording then "停止" elseif stopping then "处理中" else "开始",
                enabled = not actionPending and (recording or (state == "idle" and paused ~= true)),
                variant = if recording then "destructive" else "ghost", controlSize = "sm", flexGrow = 1,
                tooltip = if recording then "停止听写" elseif stopping then "正在识别听写内容" else "开始听写",
                onHover = hover, onClick = function() control(if recording then "stop" else "start") end }),
            ui.button({ key = "pause-btn", text = if paused then "恢复" else "暂停",
                enabled = online and type(paused) == "boolean" and not actionPending,
                variant = "ghost", controlSize = "sm", flexGrow = 1,
                tooltip = if paused then "恢复听写" else "暂停听写", onHover = hover,
                onClick = function() control(if paused then "resume" else "pause") end }),
            ui.button({ key = "repaste-btn", text = "重贴",
                enabled = online and not actionPending,
                variant = "ghost", controlSize = "sm", flexGrow = 1, tooltip = "重新粘贴上次听写结果",
                onHover = hover, onClick = function() control("repaste") end }),
            ui.button({ key = "console-btn", text = "控制台",
                variant = "ghost", controlSize = "sm", flexGrow = 1, tooltip = "打开 Web 控制台",
                onHover = hover, onClick = openConsole }),
        }),
        if statusError ~= nil then ui.label({ key = "ctl-error", text = padText(statusError, 100), maxLines = 2,
            fontSize = 12.5, color = view.danger }) else nil,
    }))
    table.insert(children, providers(data, totalChars))
    -- Keep whole rows (3 × 44 = 132 normally; 2 × 44 = 88 when statusError is shown) within 622 px.
    local recentHeight = if statusError ~= nil then 88 else 132
    table.insert(children, recent(data, todayRecs, todayDur, recentHeight))
    panel.render(view.root("voiceless-panel", hover, children))
end

local function refreshStats(reportError)
    if loading then
        return
    end
    loading = true
    local started = noctalia.runAsync({
        "sh",
        "-c",
        -- One invocation: the CLI writes the donut atomically and prints the summary.
        client.find .. ' exec "$BIN" --summary-json --donut "$1" --size 116 --no-labels --series "$2"',
        "voiceless-panel", donutPath, view.seriesCsv,
    }, function(result)
        loading = false
        local data = decodeOutput(result)
        if result.exitCode ~= 0 or data == nil then
            -- Keep the last valid donut and summary; no flicker.
            if reportError then
                noctalia.notifyError("Voiceless · 刷新", processError(result, "无法读取听写统计"))
            end
        else
            donutRev = if noctalia.fileExists(donutPath) then donutRev + 1 else 0
            summary = data
            -- Publish so the bar widget and subsequent opens stay in sync without a blank frame.
            noctalia.state.set("voiceless.summary", data)
        end
        render()
    end)
    if not started then
        loading = false
        if reportError then
            noctalia.notifyError("Voiceless · 刷新", "无法启动统计刷新")
        end
    end
end

local function refreshStatus(afterAction)
    if not afterAction and (statusRequest ~= nil or actionPending) then
        return
    end
    local request = {}
    statusRequest = request
    runCtl("status", false, function(data, err)
        if statusRequest ~= request then
            return
        end
        statusRequest = nil
        actionPending = false
        local nextState = if data ~= nil then data.state else nil
        local nextPaused = if data ~= nil then data.paused else nil
        if data ~= nil and type(nextState) ~= "string" then
            err = "守护进程未返回听写状态"
            nextState = nil
        end
        local finished = (state == "recording" or state == "stopping") and nextState == "idle"
        local changed = state ~= nextState or paused ~= nextPaused or statusError ~= err
        state, paused, statusError = nextState, nextPaused, err
        if finished then
            refreshStats()
        end
        if changed or afterAction then
            render()
        end
    end)
end

local function executeAction(action, restoreFocus)
    runCtl(action, restoreFocus, function(_, err)
        if err ~= nil then
            noctalia.notifyError("Voiceless · 听写操作", err)
        end
        refreshStatus(true)
    end)
end

function control(action)
    if actionPending then
        return
    end
    actionPending = true
    statusRequest = nil -- A snapshot taken before the action cannot update the controls after it.
    if action == "start" or action == "stop" or action == "repaste" then
        actionAfterClose = action
        panel.close()
    else
        executeAction(action, false)
    end
    render()
end

function refreshAll(reportError)
    refreshStatus(false)
    refreshStats(reportError)
    render()
end

function update()
    refreshStatus(false)
    if copiedKey ~= nil and noctalia.nowMs() >= copiedUntil then
        copiedKey = nil
        render()
    end
end

noctalia.state.watch("voiceless.summary", function(value)
    summary = value
    render()
end)

function onOpen()
    visible = true
    -- Only a preview opened from the bar hover closes on pointer exit.
    local preview = noctalia.state.get("voiceless.opening") == true
    noctalia.state.set("voiceless.opening", false)
    summary = noctalia.state.get("voiceless.summary")
    grace.setVisible(preview)
    noctalia.state.set("voiceless.visible", true)
    refreshAll()
end

function onClose()
    visible = false
    copiedKey = nil
    noctalia.state.set("voiceless.visible", false)
    grace.reset()
    if actionAfterClose ~= nil then
        local action = actionAfterClose
        actionAfterClose = nil
        executeAction(action, true)
    end
end

function onKey(chord, pressed)
    if not pressed then
        return
    end
    local lower = tostring(chord or ""):lower()
    if lower == "escape" and type(panel.close) == "function" then
        panel.close()
    elseif lower == "r" then
        refreshAll(true)
    elseif lower == "return" then
        openFullDashboard()
    end
end

panel.setWantsSecondTicks(true)
