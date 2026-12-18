local dir = noctalia.pluginDataDir()
local view = require("./tail-ui.luau")
local muted = view.muted
local listHeight = 138
local periods = { ["5h"] = "5h", weekly = "7d", daily = "1d", unknown = "—" }
local agNames = { ["Gemini Models"] = "Gemini", ["Claude and GPT models"] = "C/GPT" }
local quota = {}
local balances = false
local selectedWindow = nil
local review = nil

function quota.closeDetails()
    selectedWindow = nil
    review = nil
end

local function clock(day)
    return if day and day.observed_at then string.sub(day.observed_at, 12, 16) else "—"
end

local function refreshQuota()
    noctalia.state.set("tail.quotaCheck", "manual")
end

local function refreshCodex()
    noctalia.state.set("tail.quotaCheck", { codex = true, at = noctalia.nowMs() })
end

local function remaining(w)
    local fraction = tonumber(w.remaining_fraction)
    return if w.expired then "已过期" elseif w.disabled then "已停用"
        elseif fraction then string.format("剩余 %.2f%%", fraction * 100)
        else tostring(w.remaining_amount or "未知")
end

local function localDate(seconds)
    return if seconds then noctalia.formatTime("%Y-%m-%d %H:%M", seconds) else "未提供"
end

local function availableCards(info, now)
    if not info.reset_card_count then return nil end
    local count = info.reset_card_count
    for _, date in ipairs(info.reset_card_expiries or {}) do
        if date <= now then count -= 1 end
    end
    return math.max(0, count)
end

local function providerName(group)
    local name = string.gsub(group, "^zhipu #(%d+)$", "智谱 %1")
    return (string.gsub(name, "^codex", "Codex"))
end

local function confirmation(w, title, expiry, hover, render)
    local selection = review
    local function cancel()
        review = nil
        render()
    end
    local function confirm()
        if review ~= selection then return end
        review = nil
        noctalia.state.set("tail.useReset", selection)
        render()
    end
    local header = { view.heading("alert-triangle", "使用 1 张重置卡？", view.warning) }
    return view.section(header, listHeight, ui.column({ flexGrow = 1, paddingH = 8, gap = 9,
        align = "stretch", justify = "center" }, {
        ui.row({ align = "center" }, {
            view.label(title, 15, nil, "semibold"), ui.spacer({ flexGrow = 1 }),
            view.label(remaining(w), 14, view.accent, "semibold"),
        }),
        ui.row({ align = "center" }, {
            view.label("卡片到期", 14, muted), ui.spacer({ flexGrow = 1 }),
            view.label(expiry, 14, view.warning, "semibold"),
        }),
        view.label("将重置该账号的当前额度，无法撤销。", 14, muted),
        ui.row({ height = 44, gap = 48, align = "center", justify = "center" }, {
            ui.button({ key = "cancel-reset", glyph = "x", glyphSize = 23, width = 44,
                tooltip = "取消，保留重置卡", onHover = hover, onClick = cancel }),
            ui.button({ key = "confirm-reset", glyph = "check", glyphSize = 24, width = 44,
                variant = "destructive", tooltip = "确认使用 1 张重置卡", onHover = hover, onClick = confirm }),
        }),
    }))
end

local function codexDetails(w, hover, render, tip, stale, state)
    local info = w.codex
    local dates = info.reset_card_expiries or {}
    local count = info.reset_card_count
    local now = noctalia.nowMs() / 1000
    local period = if w.window == "weekly" then "7 天" elseif w.window == "5h" then "5 小时" else w.window
    local title = providerName(w.group) .. " · " .. period
    local available = availableCards(info, now)
    local action = state.reset
    local blocked = action and (action.pending or (action.blocked and action.target == info.reset_target))
    local canUse = not stale and not state.pending and not blocked and not w.expired and not w.disabled
        and info.reset_target and available and available > 0 and available == count
        and (not info.subscription_until or info.subscription_until > now)
    if review then
        if canUse and review.target == info.reset_target and review.revision == state.completedAt then
            return confirmation(w, title, if dates[1] then localDate(dates[1]) else "长期有效", hover, render)
        end
        review = nil
    end
    local rows = {}
    local function line(icon, name, value, color)
        table.insert(rows, ui.row({ height = 34, gap = 8, align = "center" }, {
            ui.glyph({ name = icon, size = 18, color = color or muted }),
            view.label(name, 14, muted),
            ui.spacer({ flexGrow = 1 }),
            view.label(value, 14, color, "semibold"),
        }))
    end
    if action and action.id == w.id and action.message then
        line(if action.pending then "hourglass" else "ticket", "操作", action.message,
            if action.success then view.accent else view.warning)
    end
    local loading = state.pending and not stale
    line("ticket", "重置卡", if loading or not available then "—" else available .. " 张",
        if not loading and available and available > 0 then view.accent else muted)
    if not loading and available and available > 0 then
        local shown = 0
        for _, date in ipairs(dates) do
            if date > now then
                shown += 1
                local label = if #dates > 1 then "卡 " .. shown .. " 到期"
                    elseif count > 1 then "最早到期" else "卡片到期"
                line("calendar-clock", label, localDate(date), view.warning)
            end
        end
        if #dates == 0 then
            line("calendar-clock", "卡片到期", if info.reset_target then "长期有效" else "未提供")
        elseif count > #dates then
            line("calendar-clock", "其余卡到期", "未提供")
        end
    end
    local reset = if w.reset_time then string.gsub(string.sub(w.reset_time, 1, 16), "T", " ") else "未提供"
    line("restore", "额度重置", if loading then "—" else reset)
    line("calendar-event", "订阅到期", localDate(info.subscription_until))
    local function useCard()
        if not canUse then return end
        review = { id = w.id, target = info.reset_target, revision = state.completedAt }
        render()
    end
    local header = {
        view.action("cards-back", "arrow-left", "返回额度环", hover, function() quota.closeDetails(); render() end),
        ui.row({ align = "center", tooltip = title .. "\n" .. tip, onHover = hover }, {
            ui.label({ text = title, maxWidth = 134, maxLines = 1, fontSize = 16, fontWeight = "semibold" }),
        }),
        ui.spacer({ flexGrow = 1 }),
        view.label(if stale then "缓存 · " .. remaining(w) elseif loading then "刷新中…" else remaining(w), 14,
            if stale then view.warning else view.accent, "semibold"),
        view.action("review-reset", "ticket",
            if canUse then "使用最早到期的重置卡，下一步确认" else "暂无可确认的重置卡，请刷新额度",
            hover, useCard, if canUse then "primary" else "ghost", canUse == true),
    }
    return view.list("cards-" .. w.id, header, listHeight, rows, hover)
end

local function ring(item, hover, revision, render)
    local w = item.window
    local tip = item.tip or remaining(w)
    if not item.tip and w.reset_time then
        tip ..= " · " .. string.gsub(w.reset_time, "T", " ") .. " 重置"
    end
    local image = ui.image({ key = "quota-" .. item.index .. "-" .. revision,
        path = dir .. "/tail-quota-" .. item.index .. ".png", width = 52, height = 52 })
    if not w.codex then
        return ui.row({ width = 52, align = "center", onHover = hover, onClick = refreshQuota,
            tooltip = tip }, { image })
    end
    -- Only buttons receive right clicks. The transparent hit target keeps the ring circular on hover.
    local count = availableCards(w.codex, noctalia.nowMs() / 1000)
    if count then tip ..= "\n重置卡 " .. count .. " 张" end
    return ui.row({ width = 52, gap = 0, align = "center" }, {
        image,
        ui.button({ key = "codex-" .. w.id, width = 52, height = 52, translateX = -52, opacity = 0,
            tooltip = tip .. "\n左键刷新 · 右键详情", onHover = hover, onClick = refreshCodex,
            onRightClick = function() selectedWindow = w.id; refreshCodex(); render() end }),
    })
end

local function accountHeading(column, hover)
    -- Truncate long provider names before the account number, never after it.
    local name, number = string.match(column.title, "^(.-) #(%d+)$")
    local labels = {
        ui.label({ text = name or column.title, fontSize = 13, fontWeight = "medium", color = "on_surface/0.84",
            maxLines = 1, maxWidth = if number then 49 - 8 * #number else 52 }),
    }
    if number then table.insert(labels, view.label(number, 13, view.accent, "semibold")) end
    return ui.row({ width = 52, gap = 3, align = "center", justify = "center", tooltip = column.tip,
        onHover = hover, onClick = refreshQuota }, labels)
end

local function gridRow(cells, height)
    return ui.row({ height = height, align = "center", gap = if #cells <= 5 then 16 else 0,
        justify = if #cells <= 5 then "center" else "space_between" }, cells)
end

function quota.view(hover, render)
    local state = noctalia.state.get("tail.quota") or {}
    local day = state.snapshot or {}
    local stamp = "Antigravity  " .. clock(day) .. "    Magpie  " .. clock(day.magpie)
    local warning = if state.failed then "查询失败" elseif day.warnings then table.concat(day.warnings, " · ") else nil
    local tip = if state.pending then "正在刷新额度\n" .. stamp elseif warning then warning .. "\n" .. stamp else stamp
    if selectedWindow then
        for _, w in ipairs(day.magpie and day.magpie.windows or {}) do
            if w.id == selectedWindow and w.codex then
                return codexDetails(w, hover, render, tip, state.failed or (warning and string.find(warning, "Magpie")), state)
            end
        end
        quota.closeDetails()
    end
    local groups, order, credits = {}, {}, {}
    local index = 0
    local columns, columnIndex = {}, {}
    local function collect(source, ag)
        for _, w in ipairs(source and source.windows or {}) do
            index += 1
            if w.window == "balance" then
                table.insert(credits, w)
            else
                if not groups[w.window] then
                    groups[w.window] = {}
                    table.insert(order, w.window)
                end
                local key = (if ag then "ag:" else "mp:") .. w.group
                if not columnIndex[key] then
                    table.insert(columns, { title = if ag then agNames[w.group] or w.group else providerName(w.group),
                        tip = (if ag then "Antigravity" else "Magpie") .. " · " .. w.group })
                    columnIndex[key] = #columns
                end
                groups[w.window][columnIndex[key]] = { window = w, index = index, tip = day.ring_tips and day.ring_tips[index] }
            end
        end
    end
    collect(day, true)
    collect(day.magpie, false)
    local priority = { ["5h"] = 1, daily = 2, weekly = 3 }
    table.sort(order, function(a, b)
        return (priority[a] or 4) < (priority[b] or 4)
    end)
    local showCredit = #credits > 0 and (balances or #order == 0)
    local rows = {}
    if showCredit then
        for _, w in ipairs(credits) do
            local color = if not w.credit then muted elseif string.find(w.credit, "-", 1, true) then view.series[6] else view.accent
            table.insert(rows, ui.row({ height = 23, gap = 6, align = "center" }, {
                ui.label({ text = providerName(w.group), fontSize = 14, fontWeight = "medium", maxWidth = 180, maxLines = 1 }),
                ui.spacer({ flexGrow = 1 }),
                view.label(w.credit or "未知", 14, color, "semibold"),
            }))
        end
    else
        -- Each account keeps one column across periods, including absent windows.
        for start = 1, #columns, 6 do
            local last = math.min(start + 5, #columns)
            local headings = { ui.box({ width = 26, height = 1, fill = "#00000000" }) }
            for i = start, last do
                table.insert(headings, accountHeading(columns[i], hover))
            end
            table.insert(rows, gridRow(headings, 24))
            for _, period in ipairs(order) do
                local items = groups[period]
                local cells = { ui.row({ width = 26, align = "center", tooltip = periods[period] or period, onHover = hover }, {
                    ui.label({ text = periods[period] or period, maxWidth = 26, maxLines = 2,
                        fontSize = 14, fontWeight = "semibold", color = muted }),
                }) }
                local hasWindow = false
                for i = start, last do
                    if items[i] then
                        table.insert(cells, ring(items[i], hover, state.completedAt, render))
                        hasWindow = true
                    else
                        table.insert(cells, ui.row({ width = 52, height = 52, justify = "center", align = "center",
                            onHover = hover, tooltip = "未提供 " .. (periods[period] or period) .. " 额度" }, {
                            view.label("—", 14, muted),
                        }))
                    end
                end
                if hasWindow then table.insert(rows, gridRow(cells, 57)) end
            end
        end
    end
    if #rows == 0 then
        table.insert(rows, view.label(if state.failed then "暂无额度记录，点击刷新重试" else "读取额度中…", 14, muted))
    end
    local icon = if state.pending then "hourglass" elseif warning then "alert-triangle" elseif showCredit then "wallet" else "chart-donut"
    local header = {
        ui.row({ align = "center", onHover = hover, tooltip = tip }, {
            view.heading(icon, if showCredit then "账户余额" else "剩余额度", if warning and not state.pending then view.warning else view.accent),
        }),
        ui.spacer({ flexGrow = 1 }),
    }
    local action = state.reset
    if action and action.message then
        table.insert(header, ui.label({ text = action.message, fontSize = 13,
            color = if action.success then view.accent else view.warning }))
    end
    if #credits > 0 and #order > 0 then
        table.insert(header, view.action("quota-switch", if showCredit then "chart-donut" else "wallet",
            if showCredit then "查看额度环" else "查看账户余额", hover, function() balances = not balances; render() end))
    end
    return view.list(if showCredit then "balances" else "quotas", header, listHeight, rows, hover)
end

return quota
