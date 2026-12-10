-- Voiceless attached popup panel: dictation controls, today summary, and scrollable recent activity.

local SAGE = "#5EC6A8"
local SAGE_BRIGHT = "#8AD9C2"
local CORAL = "#E57373"
local AMBER = "#E8B968"
local CAT_COLORS = { "#5EC6A8", "#7AB3F0", "#E8B968", "#B39CF0" }
local DONUT_PATH = "/tmp/voiceless-donut.png"

local summary = nil
local donutRev = 0
local loading = false
local state = nil
local paused = nil
local statusError = nil
local statusRequest = nil
local actionPending = false
local actionAfterClose = nil

local FIND_BIN = table.concat({
    'if [ -x "$HOME/.local/bin/voiceless-ui" ]; then BIN="$HOME/.local/bin/voiceless-ui";',
    'elif [ -x "$HOME/work/voiceless/voiceless-ui/target/release/voiceless-ui" ]; then BIN="$HOME/work/voiceless/voiceless-ui/target/release/voiceless-ui";',
    'else printf "%s\\n" "找不到 voiceless-ui" >&2; exit 127; fi;',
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
    local started = noctalia.runAsync({
        "sh",
        "-c",
        FIND_BIN .. [=[
            if ! pgrep -ax voiceless-ui | grep -qvE ' (--ctl|--summary-json|--donut)( |$)'; then
                setsid -f "$BIN" >/dev/null 2>&1
            fi
        ]=],
    }, function(result)
        if result.exitCode == 0 then
            panel.close()
        else
            noctalia.notifyError("Voiceless · 详情", processError(result, "无法启动 voiceless-ui"))
        end
    end)
    if not started then
        noctalia.notifyError("Voiceless · 详情", "无法启动 voiceless-ui")
    end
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
        "sh", "-c", FIND_BIN .. delay .. ' exec "$BIN" --ctl "$1"', "voiceless-panel", action,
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
    local voiceSharePct = if data ~= nil then (tonumber(data.voice_share_pct) or 0) else 0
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
            key = "refresh-btn",
            glyph = "refresh",
            controlSize = "sm",
            tooltip = "刷新",
            onClick = function()
                refreshAll(true)
            end,
        }),
        ui.button({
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
            key = "console-btn",
            text = "控制台",
            controlSize = "sm",
            flexGrow = 1,
            onClick = openConsole,
        }),
    })

    local heroChildren = {}
    if noctalia.fileExists(DONUT_PATH) then
        heroChildren[#heroChildren + 1] = ui.image({
            key = "voiceless-donut-" .. tostring(donutRev),
            path = DONUT_PATH,
            width = 132,
            height = 132,
        })
    end

    -- The stats column is only ~135 px wide (360 - panel and card paddings - 132
    -- donut - gap), so every label is short enough to stay on one row: the
    -- share and the streak are separate labels instead of one joined line.
    local statsCol = {}
    if manualToday > 0 then
        statsCol[#statsCol + 1] = ui.label({
            text = "语音 " .. fmtNum(todayChars) .. " 字",
            fontSize = 19,
            fontWeight = "bold",
            color = SAGE_BRIGHT,
        })
        statsCol[#statsCol + 1] = ui.label({
            text = "手动 " .. fmtNum(manualToday) .. " 字",
            fontSize = 13,
            fontWeight = "semibold",
            color = "#7AB3F0",
        })
        statsCol[#statsCol + 1] = ui.label({
            text = string.format("IME %s · 直出 %s", fmtNum(manualIme), fmtNum(manualDirect)),
            fontSize = 11.5,
            color = "on_surface_variant",
        })
        statsCol[#statsCol + 1] = ui.label({
            text = string.format("语音占比 %d%%", voiceSharePct),
            fontSize = 11.5,
            fontWeight = "semibold",
            color = "on_surface",
        })
        statsCol[#statsCol + 1] = ui.label({
            text = string.format("连续 %d 天", streak),
            fontSize = 11.5,
            color = "on_surface_variant",
        })
        statsCol[#statsCol + 1] = ui.label({
            text = "累计 " .. fmtNum(totalChars) .. " 字",
            fontSize = 11.5,
            fontWeight = "semibold",
            color = "on_surface",
        })
    else
        statsCol[#statsCol + 1] = ui.label({
            text = fmtNum(todayChars) .. " 字",
            fontSize = 22,
            fontWeight = "bold",
            color = SAGE_BRIGHT,
        })
        statsCol[#statsCol + 1] = ui.label({
            text = string.format("今日 %d 次 · %s", todayRecs, fmtDuration(todayDur)),
            fontSize = 12,
            color = "on_surface_variant",
        })
        statsCol[#statsCol + 1] = ui.row({ gap = 6, align = "center" }, {
            ui.glyph({ name = "sparkles", size = 13, color = "#B39CF0" }),
            ui.label({
                text = string.format("累计 %s 字", fmtNum(totalChars)),
                fontSize = 11.5,
                fontWeight = "semibold",
                color = "on_surface",
            }),
        })
        statsCol[#statsCol + 1] = ui.label({
            text = string.format("连续 %d 天", streak),
            fontSize = 11.5,
            color = "on_surface_variant",
        })
    end
    heroChildren[#heroChildren + 1] = ui.column({ gap = 5, flexGrow = 1, justify = "center" }, statsCol)

    local heroCard = ui.row({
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
            text = "Daemon " .. stateLabel,
            fontSize = 11.5,
            color = "on_surface_variant",
            flexGrow = 1,
        }),
        ui.label({
            text = if avgCpm > 0 then (tostring(avgCpm) .. " 字/分") else "",
            fontSize = 11.5,
            color = "on_surface_variant",
        }),
    })

    local scrollItems = {}

    if data ~= nil and type(data.providers) == "table" and #data.providers > 0 then
        for i, item in ipairs(data.providers) do
            local dotColor = CAT_COLORS[((i - 1) % #CAT_COLORS) + 1]
            scrollItems[#scrollItems + 1] = ui.row({
                key = "prov-" .. tostring(i),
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

    local contents = { header, actions, heroCard, statusRow }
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
        FIND_BIN .. ' "$BIN" --donut ' .. DONUT_PATH .. ' --size 132 >/dev/null 2>&1; exec "$BIN" --summary-json',
    }, function(result)
        loading = false
        donutRev = donutRev + 1
        local data = decodeOutput(result)
        if result.exitCode == 0 and data ~= nil then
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
    refreshAll()
end

function onClose()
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
