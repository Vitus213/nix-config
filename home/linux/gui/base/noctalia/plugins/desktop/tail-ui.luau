-- Shared by the TaiL preview and its quota subviews. Keep the series in donut order.
local view = {
    series = { "#4ECDC4", "#67B8E3", "#9A98EB", "#68CFA5", "#E8BC72", "#E289AE" },
    accent = "#81E6D9",
    warning = "#E8BC72",
    muted = "on_surface/0.68",
    track = "on_surface/0.10",
}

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

return view
