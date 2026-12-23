-- Shared by the TaiL and Voiceless panels and their subviews. Keep the series in donut order.
local palettes = {
    [true] = {
        series = { "#4ECDC4", "#67B8E3", "#9A98EB", "#68CFA5", "#E8BC72", "#E289AE" },
        primary = "#4ECDC4",
        accent = "#81E6D9",
        warning = "#E8BC72",
        danger = "#E57373",
        ok = "#68CFA5",
        offline = "#949EAE",
    },
    [false] = {
        series = { "#0F9D94", "#2575B8", "#6B5CE7", "#1E9E6A", "#C27803", "#C24178" },
        primary = "#0F9D94",
        accent = "#0B7A72",
        warning = "#B45309",
        danger = "#C62828",
        ok = "#1E8E5A",
        offline = "#64748B",
    },
}
for _, palette in pairs(palettes) do
    palette.seriesCsv = table.concat(palette.series, ",")
end

local view = {
    muted = "on_surface/0.68",
    track = "on_surface/0.10",
}

function view.isDark()
    if noctalia ~= nil and type(noctalia.isDarkMode) == "function" then
        return noctalia.isDarkMode() ~= false
    end
    return true
end

-- Colors are read through the metatable below so they follow dark/light switches live.
function view.palette()
    return palettes[view.isDark() ~= false]
end

setmetatable(view, { __index = function(_, k) return view.palette()[k] end })

function view.runtimeDir()
    local dir = noctalia.getenv("XDG_RUNTIME_DIR")
    if type(dir) == "string" and dir ~= "" then return dir end
    return noctalia.pluginDataDir()
end

function view.fmtDuration(secs)
    local n = math.max(0, math.floor(tonumber(secs) or 0))
    if n >= 3600 then return string.format("%dh %02dm", math.floor(n / 3600), math.floor(n / 60) % 60) end
    if n >= 60 then return string.format("%dm %02ds", math.floor(n / 60), n % 60) end
    return string.format("%ds", n)
end

function view.label(text, size, color, weight)
    return ui.label({ text = text, fontSize = size, color = color or "on_surface",
        fontWeight = weight or "medium", maxLines = 1 })
end

function view.heading(icon, title, color)
    return ui.row({ gap = 8, align = "center" }, {
        ui.glyph({ name = icon, size = 19, color = color or view.accent }),
        view.label(title, 16, nil, "semibold"),
    })
end

function view.action(key, glyph, tip, hover, click, variant, enabled)
    return ui.button({ key = key, glyph = glyph, glyphSize = 20, width = 32, controlSize = "sm",
        variant = variant or "ghost", enabled = enabled ~= false, tooltip = tip, onHover = hover, onClick = click })
end

-- Noctalia includes an 8 px inset on each side of a scroll viewport.
local inset = 8
function view.section(header, height, body)
    return ui.column({ height = 12 + 32 + 2 * inset + height, paddingH = 6, paddingV = 6, radius = 16,
        fill = "surface_container", align = "stretch", clip = true }, {
        ui.row({ height = 32, gap = 8, paddingH = 8, align = "center" }, header),
        body,
    })
end

function view.list(key, header, height, rows, hover)
    local scroll = ui.scroll({ key = key, flexGrow = 1, align = "stretch" }, {
        -- Empty space in the scroll viewport also needs to keep the panel open.
        ui.column({ minHeight = height, align = "stretch", onHover = hover }, rows),
    })
    -- The host clips after the inset. Clip to whole rows so adjacent text cannot peek through.
    return view.section(header, height, ui.column({ height = height, translateY = inset, clip = true }, {
        ui.column({ height = height + 2 * inset, translateY = -inset }, { scroll }),
    }))
end

function view.root(key, hover, children)
    return ui.column({ key = key, gap = 8, paddingH = 12, paddingV = 8, radius = 20,
        fill = "surface_container_low", flexGrow = 1, align = "stretch", onHover = hover }, children)
end

function view.header(icon, title, subtitle, actions, iconColor)
    return ui.row({ height = 34, paddingH = 4, gap = 9, align = "center" }, {
        ui.glyph({ name = icon, size = 22, color = iconColor or view.accent }),
        view.label(title, 19, nil, "bold"),
        view.label(subtitle, 14, view.muted),
        ui.spacer({ flexGrow = 1 }),
        ui.row({ gap = 4, radius = 12, fill = "on_surface/0.06", align = "center" }, actions),
    })
end

function view.metric(label, value, color, tooltip, hover)
    return ui.row({ height = 21, align = "center", tooltip = tooltip, onHover = hover }, {
        view.label(label, 14, view.muted),
        ui.spacer({ flexGrow = 1 }),
        view.label(value, 15, color, "semibold"),
    })
end

function view.progress(progress, fill, width)
    return ui.progress({ progress = progress, height = 5, radius = 3, fill = fill or view.series[1],
        track = view.track, width = width })
end

function view.numberCell(text, width, color)
    return ui.row({ width = width, justify = "end", align = "center" }, { view.label(text, 13, color) })
end

-- opts: key, color, name, progress, value, percent, onHover, tooltip
function view.rankRow(opts)
    local color = opts.color
    return ui.row({ key = opts.key, height = 26, gap = 8, align = "center",
        onHover = opts.onHover, tooltip = opts.tooltip }, {
        ui.box({ width = 8, height = 8, radius = 4, fill = color }),
        ui.label({ text = opts.name, fontSize = 14, fontWeight = "medium", color = "on_surface",
            maxLines = 1, maxWidth = 116, flexGrow = 1 }),
        view.progress(opts.progress or 0, color, 70),
        view.numberCell(opts.value, 64),
        view.numberCell(opts.percent, 38, view.muted),
    })
end

-- left (116 px donut) and stats flank a center overlay when centerValue is given.
function view.hero(left, stats, centerValue, centerLabel)
    local visual = left
    if centerValue ~= nil then
        local valueText = tostring(centerValue)
        local overlay = ui.column({ width = 116, height = 116, gap = 2, translateX = if left ~= nil then -116 else 0,
            align = "center", justify = "center" }, {
            ui.label({ text = valueText, fontSize = if #valueText >= 7 then 15 else 17, color = "on_surface",
                fontWeight = "bold", maxLines = 1, maxWidth = 74 }),
            ui.label({ text = tostring(centerLabel or ""), fontSize = 12, color = view.muted,
                fontWeight = "medium", maxLines = 1, maxWidth = 74 }),
        })
        visual = if left ~= nil then ui.row({ width = 116, height = 116, gap = 0, align = "center" }, { left, overlay })
            else overlay
    end
    return ui.row({ paddingH = 14, paddingV = 8, radius = 16, fill = "surface_container",
        align = "center", justify = "space_between" }, {
        visual, ui.column({ width = 206, gap = 6, align = "stretch" }, stats),
    })
end

-- Keeps a hover panel alive across the gap between the bar and the panel.
function view.createHoverGrace(opts)
    local hoverKey, barState = opts.hoverKey, opts.barState or "bar"
    local graceMs, canDismiss = opts.graceMs or 300, opts.canDismiss
    local visible, inside = false, false
    local closeAt = nil

    local function scheduleClose()
        local leaving = visible and not inside and noctalia.state.get(hoverKey) ~= barState
        closeAt = if leaving then noctalia.nowMs() + graceMs else nil
        panel.setNeedsFrameTick(leaving)
    end

    noctalia.state.watch(hoverKey, function(state)
        if not visible then return end
        if canDismiss and canDismiss(state) then
            panel.close()
        else
            scheduleClose()
        end
    end)

    return {
        hover = function(state)
            inside = state == "true"
            scheduleClose()
        end,
        scheduleClose = scheduleClose,
        onFrameTick = function()
            if closeAt and noctalia.nowMs() >= closeAt then
                closeAt = nil
                panel.setNeedsFrameTick(false)
                panel.close()
            end
        end,
        setVisible = function(shown)
            visible = shown
            inside = false
            scheduleClose()
        end,
        reset = function()
            visible = false
            inside = false
            closeAt = nil
            panel.setNeedsFrameTick(false)
        end,
    }
end

-- Noctalia staggers the first timer tick by up to half an interval, so the dwell runs on a fast tick.
function view.createBarDwell(opts)
    local refreshMs, dwellMs = opts.refreshMs, opts.dwellMs or 500
    local visibleKey, onOpen = opts.visibleKey, opts.onOpen
    local onRefresh, onIdle = opts.onRefresh, opts.onIdle or opts.onRefresh
    -- Hosts that pace the idle interval from the last fetch can restore it here.
    local onResume = opts.onResume or function() noctalia.setUpdateInterval(refreshMs) end
    local previewAt, lastRefresh = nil, 0

    local function cancel()
        if previewAt then
            previewAt = nil
            onResume(lastRefresh)
        end
    end

    return {
        onHover = function(inside)
            if not inside then
                cancel()
            elseif not noctalia.state.get(visibleKey) then
                previewAt = noctalia.nowMs() + dwellMs
                noctalia.setUpdateInterval(50)
            end
        end,
        update = function()
            if not previewAt then
                lastRefresh = noctalia.nowMs()
                onIdle()
                return
            end
            if noctalia.nowMs() < previewAt then return end
            cancel()
            local now = noctalia.nowMs()
            if now - lastRefresh >= refreshMs then
                lastRefresh = now
                onRefresh()
            end
            if not noctalia.state.get(visibleKey) then onOpen() end
        end,
        cancel = cancel,
        -- Records a host-initiated refresh so an opening dwell does not fetch again.
        markRefresh = function()
            lastRefresh = noctalia.nowMs()
        end,
    }
end

return view
