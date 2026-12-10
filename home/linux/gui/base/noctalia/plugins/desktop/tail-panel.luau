-- TaiL attached popup panel: crisp 2x HiDPI donut pie chart + Top 6 ranking + Token summary.
-- Opened by clicking the turquoise TaiL icon in the top bar; includes a one-click button
-- to open the full native Rust Wayland dashboard.

local TURQ = "#4ECDC4"
local TURQ_BRIGHT = "#81E6D9"
local CAT_COLORS = { "#4ECDC4", "#67B8E3", "#9A98EB", "#68CFA5", "#E8BC72", "#E289AE" }
local DONUT_PATH = "/tmp/tailctl-donut.png"

local summary = nil
local donutRev = 0
local loading = false

local FIND_BIN = table.concat({
    'if [ -x "$HOME/.local/bin/tailctl" ]; then BIN="$HOME/.local/bin/tailctl";',
    'elif [ -x "$HOME/work/tail/target/release/tailctl" ]; then BIN="$HOME/work/tail/target/release/tailctl";',
    'elif command -v tailctl >/dev/null 2>&1; then BIN="$(command -v tailctl)";',
    'else exit 127; fi;',
}, " ")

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

local function openFullDashboard()
    noctalia.runAsync({ "sh", "-c", FIND_BIN .. ' exec "$BIN" open' })
    if type(panel.close) == "function" then
        panel.close()
    end
end

local function render()
    local data = summary
    local active = if data ~= nil then (tonumber(data.active_seconds) or 0) else 0
    local idle = if data ~= nil then (tonumber(data.idle_seconds) or 0) else 0
    local total = active + idle
    local focusPct = if total > 0 then math.floor((active / total) * 100 + 0.5) else 0

    local header = ui.row({ gap = 8, align = "center" }, {
        ui.glyph({ name = "clock", size = 18, color = TURQ }),
        ui.label({
            text = if data ~= nil then ("TaiL · " .. tostring(data.date or "今日")) else "TaiL",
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
                refreshAll()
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

    local heroChildren = {}
    if noctalia.fileExists(DONUT_PATH) then
        heroChildren[#heroChildren + 1] = ui.image({
            key = "tail-donut-" .. tostring(donutRev),
            path = DONUT_PATH,
            width = 136,
            height = 136,
        })
    end

    local statsCol = {
        ui.label({
            text = formatDuration(active),
            fontSize = 22,
            fontWeight = "bold",
            color = TURQ_BRIGHT,
        }),
        ui.label({
            text = string.format("专注 %d%%", focusPct),
            fontSize = 12,
            color = "on_surface_variant",
        }),
        ui.label({
            text = "空闲 " .. formatDuration(idle),
            fontSize = 12,
            color = "on_surface_variant",
        }),
    }
    if data ~= nil and data.tokens_available then
        statsCol[#statsCol + 1] = ui.row({ gap = 5, align = "center" }, {
            ui.glyph({ name = "sparkles", size = 14, color = "#9A98EB" }),
            ui.label({
                text = "Token " .. formatTokens(data.tokens_today),
                fontSize = 12,
                fontWeight = "semibold",
                color = "on_surface",
            }),
        })
    end
    heroChildren[#heroChildren + 1] = ui.column({ gap = 6, flexGrow = 1, justify = "center" }, statsCol)

    local heroCard = ui.row({
        gap = 14,
        padding = 12,
        radius = 16,
        fill = "surface_container",
        align = "center",
    }, heroChildren)

    local rankRows = {}
    if data ~= nil and type(data.top_apps) == "table" and #data.top_apps > 0 then
        for i, item in ipairs(data.top_apps) do
            local sec = tonumber(item.seconds) or 0
            local pct = if active > 0 then math.floor((sec / active) * 100 + 0.5) else 0
            local dotColor = CAT_COLORS[((i - 1) % #CAT_COLORS) + 1]
            rankRows[#rankRows + 1] = ui.row({
                key = "app-" .. tostring(i),
                gap = 8,
                paddingH = 10,
                paddingV = 6,
                radius = 12,
                fill = "surface_container_low",
                align = "center",
            }, {
                ui.box({ width = 8, height = 8, radius = 4, fill = dotColor }),
                ui.label({
                    text = tostring(item.name or item.app or "?"),
                    fontSize = 12.5,
                    fontWeight = "medium",
                    color = "on_surface",
                    flexGrow = 1,
                }),
                ui.label({
                    text = string.format("%s (%d%%)", formatDuration(sec), pct),
                    fontSize = 12,
                    color = "on_surface_variant",
                }),
            })
        end
    else
        rankRows[#rankRows + 1] = ui.label({
            text = if loading then "加载中..." else "暂无应用记录",
            fontSize = 12,
            color = "on_surface_variant",
        })
    end

    local awRow = nil
    if data ~= nil and type(data.aw) == "table" then
        local online = data.aw.server_online == true
        local watchers = if type(data.aw.watchers) == "table" then data.aw.watchers else {}
        local onlineWatchers = 0
        for _, w in ipairs(watchers) do
            if w.state == "online" or w.state == "stale" then
                onlineWatchers = onlineWatchers + 1
            end
        end
        awRow = ui.row({
            key = "aw-health-bar",
            gap = 8,
            paddingH = 10,
            paddingV = 6,
            radius = 12,
            fill = "surface_container_low",
            align = "center",
        }, {
            ui.box({
                width = 8,
                height = 8,
                radius = 4,
                fill = if online then "#68CFA5" else "#E289AE",
            }),
            ui.label({
                text = if online
                    then string.format("ActivityWatch 在线 · %d/%d 插件活跃", onlineWatchers, #watchers)
                    else "ActivityWatch 离线",
                fontSize = 11.5,
                color = "on_surface_variant",
                flexGrow = 1,
            }),
        })
    end

    local rootChildren = { header, heroCard }
    if awRow ~= nil then
        rootChildren[#rootChildren + 1] = awRow
    end
    rootChildren[#rootChildren + 1] = ui.scroll({
        key = "tail-apps-scroll",
        gap = 5,
        flexGrow = 1,
        align = "stretch",
    }, rankRows)

    panel.render(ui.column({
        key = "tail-panel-root",
        gap = 10,
        paddingH = 14,
        paddingV = 12,
        flexGrow = 1,
        align = "stretch",
    }, rootChildren))
end

function refreshAll()
    if loading then
        return
    end
    loading = true
    noctalia.runAsync({
        "sh",
        "-c",
        FIND_BIN .. ' "$BIN" donut --out ' .. DONUT_PATH .. ' --size 136 >/dev/null 2>&1; curl -sf --max-time 1 http://127.0.0.1:5678/api/bar || "$BIN" status --json',
    }, function(result)
        loading = false
        donutRev = donutRev + 1
        if result.exitCode == 0 and type(result.stdout) == "string" and result.stdout ~= "" then
            local ok, data = pcall(noctalia.json.decode, result.stdout)
            if ok and type(data) == "table" then
                summary = data
            end
        end
        render()
    end)
end

function onOpen()
    refreshAll()
    render()
end

function onKey(chord, pressed)
    if not pressed then
        return
    end
    local lower = tostring(chord or ""):lower()
    if lower == "escape" and type(panel.close) == "function" then
        panel.close()
    elseif lower == "r" then
        refreshAll()
    elseif lower == "return" then
        openFullDashboard()
    end
end

render()
