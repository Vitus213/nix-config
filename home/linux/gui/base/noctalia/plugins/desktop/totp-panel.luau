-- TOTP attached hover panel: scrollable 2FA list with click-to-copy-and-paste
-- and inline check feedback (no notification popups on success).

local scripts = "~/.config/noctalia/scripts/totp/"
local listArgv = { "python3", "-B", noctalia.expandPath(scripts .. "totp-helper.py"), "list" }
local pasteScript = noctalia.expandPath(scripts .. "totp-paste.sh")
local muted = "on_surface_variant"
local CHECK_COLOR = "#5EC6A8"
local FLASH_CLOSE_MS = 220

local visible = false
local inside = false
local loading = false
local closeAt = nil
local hoveredKey = nil
local copiedIndex = nil
local payload = nil
local lastError = nil
local pendingPasteIndex = nil
local refresh

-- Keep the panel alive across the small gap between the bar icon and the popup,
-- or close shortly after showing the inline check feedback on click.
local function scheduleClose()
    if copiedIndex ~= nil then
        panel.setNeedsFrameTick(true)
        return
    end
    local leaving = visible and not inside and noctalia.state.get("totp.hover") ~= "bar"
    closeAt = if leaving then noctalia.nowMs() + 300 else nil
    panel.setNeedsFrameTick(leaving)
end

function onFrameTick()
    if closeAt and noctalia.nowMs() >= closeAt then
        closeAt = nil
        panel.setNeedsFrameTick(false)
        panel.close()
    end
end

local function onRootHover(state)
    inside = state == "true"
    if not inside then
        hoveredKey = nil
    end
    scheduleClose()
end

noctalia.state.watch("totp.hover", function(state)
    if not visible then
        return
    end
    if state == "close" then
        panel.close()
    else
        scheduleClose()
    end
end)

local function itemColor(color)
    if color == "error" or color == "tertiary" or color == "primary" then
        return color
    end
    return "primary"
end

local function render()
    if not visible then
        return
    end

    local data = payload
    local items = if data and type(data.items) == "table" then data.items else {}
    local remaining = if data then (tonumber(data.remaining) or 0) else 0
    local period = if data then math.max(1, tonumber(data.period) or 30) else 30
    local headerColor = itemColor(if data then data.color else "primary")
    local countText = if #items > 0 then string.format("%d 项", #items) else ""

    local header = ui.row({ gap = 8, align = "center" }, {
        ui.glyph({
            name = if copiedIndex ~= nil then "check" else "lock",
            size = 17,
            color = if copiedIndex ~= nil then CHECK_COLOR else headerColor,
        }),
        ui.label({
            text = if copiedIndex ~= nil then "已复制" else "二次认证",
            fontSize = 14,
            fontWeight = "bold",
            color = if copiedIndex ~= nil then CHECK_COLOR else "on_surface",
        }),
        ui.label({
            text = countText,
            fontSize = 11.5,
            color = muted,
        }),
        ui.spacer({ flexGrow = 1 }),
        ui.label({
            text = if data and data.ok then string.format("%ds", remaining) else "",
            fontSize = 12,
            fontWeight = "semibold",
            color = headerColor,
        }),
        ui.button({
            key = "totp-refresh",
            glyph = "refresh",
            controlSize = "sm",
            tooltip = "刷新验证码",
            onHover = onRootHover,
            onClick = function()
                refresh(true)
            end,
        }),
    })

    local rows = {}
    for _, item in ipairs(items) do
        local idx = tonumber(item.index) or 0
        local rowKey = "totp-item-" .. tostring(idx)
        local isHovered = hoveredKey == rowKey
        local isCopied = copiedIndex == idx
        local codeColor = if isCopied then CHECK_COLOR else itemColor(item.color)
        local hasError = type(item.error) == "string" and item.error ~= ""
        local nameColChildren = {
            ui.label({
                text = tostring(item.name or "?"),
                fontSize = 13.5,
                fontWeight = "semibold",
                maxLines = 1,
                color = if isCopied then CHECK_COLOR else "on_surface",
            }),
        }
        if type(item.account) == "string" and item.account ~= "" then
            table.insert(nameColChildren, ui.label({
                text = item.account,
                fontSize = 11,
                maxLines = 1,
                color = muted,
            }))
        elseif hasError then
            table.insert(nameColChildren, ui.label({
                text = item.error,
                fontSize = 11,
                maxLines = 1,
                color = "error",
            }))
        end

        local rightChildren = {
            ui.label({
                text = tostring(item.formatted or item.code or "------"),
                fontSize = 15,
                fontWeight = "bold",
                color = if hasError then "error" else codeColor,
            }),
        }
        local itemPeriod = tonumber(item.period) or 30
        if not hasError and itemPeriod ~= 30 then
            table.insert(rightChildren, ui.label({
                text = string.format("%ds", tonumber(item.remaining) or 0),
                fontSize = 11,
                color = codeColor,
            }))
        end
        table.insert(rightChildren, ui.glyph({
            name = if isCopied then "check" else "copy",
            size = if isCopied then 16 else 14,
            color = if isCopied then CHECK_COLOR elseif isHovered then "primary" else muted,
        }))

        table.insert(rows, ui.row({
            key = rowKey,
            gap = 10,
            paddingH = 12,
            paddingV = 8,
            radius = 12,
            fill = if isCopied or isHovered then "surface_container_high" else "surface_container",
            border = if isCopied then CHECK_COLOR else nil,
            borderWidth = if isCopied then 1 else 0,
            align = "center",
            onHover = function(state)
                if state == "true" then
                    inside = true
                    if hoveredKey ~= rowKey then
                        hoveredKey = rowKey
                        render()
                    end
                else
                    if hoveredKey == rowKey then
                        hoveredKey = nil
                        render()
                    end
                end
                scheduleClose()
            end,
            onClick = function()
                if not hasError and idx > 0 and copiedIndex == nil then
                    copiedIndex = idx
                    pendingPasteIndex = idx
                    noctalia.state.set("totp.copied", noctalia.nowMs())
                    closeAt = noctalia.nowMs() + FLASH_CLOSE_MS
                    panel.setNeedsFrameTick(true)
                    render()
                end
            end,
        }, {
            ui.column({ gap = 1, flexGrow = 1, align = "stretch" }, nameColChildren),
            ui.row({ gap = 6, align = "center" }, rightChildren),
        }))
    end

    if #rows == 0 then
        local msg = lastError or (if data and type(data.error) == "string" and data.error ~= "" then data.error else "正在读取验证码…")
        table.insert(rows, ui.column({
            paddingH = 10,
            paddingV = 18,
            align = "center",
            justify = "center",
            gap = 6,
        }, {
            ui.glyph({ name = "lock", size = 22, color = muted }),
            ui.label({
                text = msg,
                fontSize = 12.5,
                maxLines = 3,
                color = if lastError or (data and not data.ok) then "error" else muted,
            }),
        }))
    end

    local children = { header }
    if data and data.ok then
        table.insert(children, ui.progress({
            progress = remaining / period,
            height = 4,
            radius = 2,
            fill = if copiedIndex ~= nil then CHECK_COLOR else headerColor,
            track = "surface_container_highest",
        }))
    end
    table.insert(children, ui.scroll({
        key = "totp-scroll",
        flexGrow = 1,
        gap = 6,
        align = "stretch",
    }, rows))
    table.insert(children, ui.row({ paddingH = 2, align = "center" }, {
        ui.label({
            text = "点击任意条目自动复制并粘贴",
            fontSize = 11,
            color = muted,
        }),
    }))

    panel.render(ui.column({
        key = "totp-panel-root",
        gap = 8,
        paddingH = 12,
        paddingV = 10,
        radius = 18,
        fill = "surface_container_low",
        flexGrow = 1,
        align = "stretch",
        onHover = onRootHover,
    }, children))
end

refresh = function(force)
    if not visible then
        return
    end
    if loading and not force then
        return
    end
    loading = true
    local started = noctalia.runAsync(listArgv, function(result)
        loading = false
        if result.exitCode ~= 0 or result.timedOut or result.stdoutTruncated then
            lastError = "TOTP 脚本执行失败或超时"
            render()
            return
        end
        local ok, decoded = pcall(noctalia.json.decode, result.stdout or "")
        if not ok or type(decoded) ~= "table" then
            lastError = "TOTP 返回数据格式无效"
            render()
            return
        end
        lastError = nil
        payload = decoded
        render()
    end)
    if not started then
        loading = false
        lastError = "无法启动 TOTP 列表脚本"
        render()
    end
end

function update()
    if visible and copiedIndex == nil then
        refresh(false)
    end
end

noctalia.state.watch("totp.refresh", function()
    if visible then
        refresh(true)
    end
end)

function onOpen()
    visible = true
    inside = false
    hoveredKey = nil
    copiedIndex = nil
    pendingPasteIndex = nil
    noctalia.state.set("totp.visible", true)
    panel.setWantsSecondTicks(true)
    scheduleClose()
    render()
    refresh(true)
end

function onClose()
    visible = false
    inside = false
    hoveredKey = nil
    copiedIndex = nil
    closeAt = nil
    noctalia.state.set("totp.visible", false)
    panel.setWantsSecondTicks(false)
    panel.setNeedsFrameTick(false)
    if pendingPasteIndex ~= nil then
        local idx = pendingPasteIndex
        pendingPasteIndex = nil
        noctalia.runAsync({ pasteScript, tostring(idx) })
    end
end
