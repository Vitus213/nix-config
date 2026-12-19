-- Voiceless attached popup panel: dictation controls, today summary, and scrollable recent activity.

local SAGE = "#5EC6A8"
local SAGE_BRIGHT = "#8AD9C2"
local CORAL = "#E57373"
local AMBER = "#E8B968"
local CAT_COLORS = { "#5EC6A8", "#7AB3F0", "#E8B968", "#B39CF0" }
local client = require("./voiceless-client.luau")
local DONUT_PATH = (noctalia.getenv("XDG_RUNTIME_DIR") or noctalia.pluginDataDir()) .. "/voiceless-donut.png"

local summary = nil
local donutRev = 0
local loading = false
local state = nil
local paused = nil
local statusError = nil
local statusRequest = nil
local actionPending = false
local actionAfterClose = nil

-- Crossing the bar edge briefly leaves both surfaces. Only tick during that gap.
local preview = false
local target = nil
local dismissAt = nil
local function trackPointer()
    local leaving = preview and not target and noctalia.state.get("voiceBar") ~= "inside"
    dismissAt = if leaving then noctalia.nowMs() + 320 else nil
    panel.setNeedsFrameTick(leaving)
end

function onFrameTick()
    if dismissAt and noctalia.nowMs() >= dismissAt then
        dismissAt = nil
        panel.setNeedsFrameTick(false)
        panel.close()
    end
end

function onPanelHover(inside, key)
    if inside == "true" then
        target = key
    elseif target == key then
        target = nil
    end
    trackPointer()
end

noctalia.state.watch("voiceBar", function(value)
    if value == "details" then
        panel.close()
    elseif preview then
        trackPointer()
    end
end)

local function fmtNum(n)
    local v = math.floor(tonumber(n) or 0)
    local s = tostring(v)
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then
        out = out:sub(2)
    end
    return out
end

local function fmtDuration(secs)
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

local function label(text, size, color, weight)
    return ui.label({ text = text, fontSize = size, color = color or "on_surface_variant", fontWeight = weight or "medium", maxLines = 1 })
end

local function week(data)
    local voice = data.spark7 or {}
    local manual = data.spark7_manual or {}
    local peak = 1
    for i = 1, 7 do peak = math.max(peak, voice[i] or 0, manual[i] or 0) end
    local function bar(value, color)
        local n = value or 0
        return ui.box({ width = 5, radius = 2, height = math.max(2, math.floor(23 * n / peak + 0.5)),
            fill = if n > 0 then color else "on_surface/0.13" })
    end
    local days = {}
    for i = 1, 7 do
        days[i] = ui.row({ gap = 2, align = "end" }, { bar(voice[i], SAGE), bar(manual[i], CAT_COLORS[2]) })
    end
    return ui.row({ gap = 5, align = "center" }, {
        label("近 7 天", 11.5), ui.row({ gap = 5, height = 24, align = "end" }, days),
    })
end

local function render()
    local data = summary
    local online = state == "idle" or state == "recording" or state == "stopping"
    local recording = state == "recording"
    local startOrStop = if recording then "stop" else "start"
    local pauseOrResume = if paused then "resume" else "pause"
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
    local stateLabel = if statusError ~= nil then "状态不可用" elseif state == nil then "连接中" else "状态未知"
    local stateColor = if statusError ~= nil then CORAL else AMBER
    if state == "idle" then
        stateLabel = "就绪"
        stateColor = SAGE
    elseif state == "recording" then
        stateLabel = "聆听中"
        stateColor = CORAL
    elseif state == "stopping" then
        stateLabel = "识别中"
        stateColor = AMBER
    end
    if online and paused then
        stateLabel = if state == "idle" then "已暂停" else stateLabel .. " · 已暂停"
        if state == "idle" then
            stateColor = AMBER
        end
    end
    local backend = if data ~= nil then tostring(data.backend or "") else ""
    if backend ~= "" then
        stateLabel = stateLabel .. " · " .. backend
    end

    local header = ui.row({ gap = 8, align = "center" }, {
        ui.glyph({ name = "microphone", size = 18, color = SAGE }),
        ui.label({
            text = if data ~= nil then ("Voiceless · " .. tostring(data.date or "今日")) else "Voiceless",
            fontSize = 14,
            fontWeight = "bold",
            color = "on_surface",
        }),
        ui.spacer({ flexGrow = 1 }),
        ui.button({
            onHover = "onPanelHover",
            key = "refresh-btn",
            glyph = "refresh",
            controlSize = "sm",
            tooltip = "刷新",
            onClick = function()
                refreshAll(true)
            end,
        }),
        ui.button({
            onHover = "onPanelHover",
            key = "open-full-btn",
            text = "详情",
            glyph = "external-link",
            variant = "primary",
            controlSize = "sm",
            onClick = openFullDashboard,
        }),
    })

    local actions = ui.row({ gap = 6, align = "center" }, {
        ui.button({
            onHover = "onPanelHover",
            key = "dictation-btn",
            text = if recording then "停止听写" else "开始听写",
            enabled = not actionPending and (recording or (state == "idle" and paused ~= true)),
            variant = "primary",
            controlSize = "sm",
            flexGrow = 1,
            onClick = function()
                control(startOrStop)
            end,
        }),
        ui.button({
            onHover = "onPanelHover",
            key = "pause-btn",
            text = if paused then "恢复" else "暂停",
            enabled = online and type(paused) == "boolean" and not actionPending,
            controlSize = "sm",
            flexGrow = 1,
            onClick = function()
                control(pauseOrResume)
            end,
        }),
        ui.button({
            onHover = "onPanelHover",
            key = "repaste-btn",
            text = "重新粘贴",
            enabled = online and not actionPending,
            controlSize = "sm",
            flexGrow = 1,
            onClick = function()
                control("repaste")
            end,
        }),
        ui.button({
            onHover = "onPanelHover",
            key = "console-btn",
            text = "控制台",
            controlSize = "sm",
            flexGrow = 1,
            onClick = openConsole,
        }),
    })

    local heroChildren = {}
    if data and donutRev > 0 then
        heroChildren[#heroChildren + 1] = ui.image({
            key = "voiceless-donut-" .. tostring(donutRev),
            path = DONUT_PATH,
            width = 112,
            height = 112,
        })
    elseif data then
        heroChildren[1] = ui.column({ width = 112, height = 112, gap = 4, align = "center", justify = "center" }, {
            label(tostring(data.voice_share_pct or 0) .. "%", 23, SAGE_BRIGHT, "bold"),
            label("语音占比", 12),
        })
    end

    local stats = {}
    if data == nil then
        stats[1] = label(if loading then "正在读取统计…" else "暂无统计", 13)
    else
        stats[1] = label("语音  " .. fmtNum(todayChars) .. " 字", 18, SAGE_BRIGHT, "bold")
        stats[2] = label(string.format("%d 次 · %s · 连续 %d 天", todayRecs, fmtDuration(todayDur), streak), 11.5)
        stats[3] = label(string.format("手动  %s 字", fmtNum(manualToday)), 14, CAT_COLORS[2], "semibold")
        stats[4] = label(string.format("输入法 %s · 直出 %s", fmtNum(manualIme), fmtNum(manualDirect)), 11.5)
        if pasteToday > 0 then
            stats[5] = label(string.format("粘贴 %s 字", fmtNum(pasteToday)), 11.5)
        end
        stats[#stats + 1] = week(data)
    end
    heroChildren[#heroChildren + 1] = ui.column({ gap = 5, flexGrow = 1, justify = "center" }, stats)

    local heroCard = ui.row({
        minHeight = 145,
        gap = 14,
        padding = 12,
        radius = 16,
        fill = "surface_container",
        align = "center",
    }, heroChildren)

    local statusRow = ui.row({
        key = "daemon-health-bar",
        gap = 8,
        paddingH = 10,
        paddingV = 6,
        radius = 12,
        fill = "surface_container_low",
        align = "center",
    }, {
        ui.box({ width = 8, height = 8, radius = 4, fill = stateColor }),
        ui.label({
            text = stateLabel,
            maxLines = 1,
            fontSize = 11.5,
            color = "on_surface_variant",
            flexGrow = 1,
        }),
        ui.label({
            text = if data then "累计 " .. fmtNum(totalChars) .. " 字" else "",
            fontSize = 11.5,
            color = "on_surface_variant",
        }),
    })

    local scrollItems = {}
    if avgCpm > 0 then
        scrollItems[1] = label("平均 " .. tostring(avgCpm) .. " 字/分", 11.5)
    end

    if data ~= nil and type(data.providers) == "table" and #data.providers > 0 then
        for i, item in ipairs(data.providers) do
            local dotColor = CAT_COLORS[((i - 1) % #CAT_COLORS) + 1]
            scrollItems[#scrollItems + 1] = ui.row({
                key = "prov-" .. tostring(i),
                onHover = "onPanelHover",
                gap = 8,
                paddingH = 10,
                paddingV = 6,
                radius = 12,
                fill = "surface_container_low",
                align = "center",
            }, {
                ui.box({ width = 8, height = 8, radius = 4, fill = dotColor }),
                ui.label({
                    text = tostring(item.label or item.id or "?"),
                    fontSize = 12.5,
                    fontWeight = "medium",
                    color = "on_surface",
                    flexGrow = 1,
                }),
                ui.label({
                    text = string.format("%d 次 (%d%%)", tonumber(item.count) or 0, tonumber(item.pct) or 0),
                    fontSize = 12,
                    color = "on_surface_variant",
                }),
            })
        end
    end

    if data ~= nil and type(data.recent) == "table" and #data.recent > 0 then
        for i, rec in ipairs(data.recent) do
            scrollItems[#scrollItems + 1] = ui.row({
                key = "rec-" .. tostring(i),
                onHover = "onPanelHover",
                gap = 8,
                paddingH = 10,
                paddingV = 7,
                radius = 12,
                fill = "surface_container_low",
                align = "center",
            }, {
                ui.box({ width = 6, height = 6, radius = 3, fill = SAGE }),
                ui.column({ gap = 2, flexGrow = 1 }, {
                    ui.label({
                        text = padText(rec.text, 18),
                        fontSize = 12,
                        fontWeight = "medium",
                        color = "on_surface",
                    }),
                    ui.label({
                        text = string.format("%s · %d 字 · %s", tostring(rec.time or ""), tonumber(rec.chars) or 0, tostring(rec.provider or "")),
                        fontSize = 10.5,
                        color = "on_surface_variant",
                    }),
                }),
            })
        end
    elseif #scrollItems == 0 then
        scrollItems[#scrollItems + 1] = ui.label({
            text = if loading then "加载中..." else "暂无听写记录",
            fontSize = 12,
            color = "on_surface_variant",
        })
    end

    local contents = { header, heroCard, statusRow, actions }
    if statusError ~= nil then
        contents[#contents + 1] = ui.label({
            key = "ctl-error",
            text = padText(statusError, 100),
            maxWidth = 350,
            maxLines = 2,
            fontSize = 11.5,
            color = CORAL,
        })
    end
    contents[#contents + 1] = ui.scroll({
        key = "voiceless-panel-scroll",
        flexGrow = 1,
        gap = 5,
        align = "stretch",
    }, scrollItems)
    panel.render(ui.column({
        key = "voiceless-panel-root",
        onHover = "onPanelHover",
        gap = 10,
        paddingH = 14,
        paddingV = 12,
        flexGrow = 1,
        align = "stretch",
    }, contents))
end

local function refreshStats(reportError)
    if loading then
        return
    end
    loading = true
    local started = noctalia.runAsync({
        "sh",
        "-c",
        client.find .. ' "$BIN" --donut "$1" --size 112 >/dev/null 2>&1 || rm -f -- "$1"; exec "$BIN" --summary-json',
        "voiceless-panel", DONUT_PATH,
    }, function(result)
        loading = false
        local data = decodeOutput(result)
        if result.exitCode == 0 and data ~= nil then
            donutRev = if noctalia.fileExists(DONUT_PATH) then donutRev + 1 else 0
            summary = data
        elseif reportError then
            noctalia.notifyError("Voiceless · 刷新", processError(result, "无法读取听写统计"))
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
end

function onOpen()
    noctalia.state.set("voicePanelOpen", true)
    preview = noctalia.state.get("voiceOpening") == true
    noctalia.state.set("voiceOpening", false)
    target = nil
    trackPointer()
    refreshAll()
end

function onClose()
    noctalia.state.set("voicePanelOpen", false)
    preview, target, dismissAt = false, nil, nil
    panel.setNeedsFrameTick(false)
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
render()
