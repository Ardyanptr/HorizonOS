local tui = {}

local drivers = load_module("/drivers/drivers.lua")
local display = drivers.load("display")

tui.theme = {
    background = 0x10151D,
    border = 0x39485C,
    text = 0xEDF2FA,
    muted = 0xA1AEC1,
    accent = 0x60A5FA
}

function tui.ease(t)
    t = math.max(0, math.min(1, t))
    return 1 - (1 - t)^3
end

function tui.blend(from, to, t)
    local color = 0
    for shift = 0, 16, 8 do
        local scale = 2^shift
        local a = math.floor(from / scale) % 256
        local b = math.floor(to / scale) % 256
        color = color + math.floor(a + (b - a) * t + 0.5) * scale
    end
    return color
end

local function bounds(x, y, w, h)
    return {x = x, y = y, w = w, h = h}
end

function tui.touch(box, x, y)
    return box and x >= box.x and x < box.x + box.w
        and y >= box.y and y < box.y + box.h
end

local function fit(msg, w)
    if unicode.len(msg) > w then
        return unicode.sub(msg, 1, w)
    end
    return msg
end

function tui.panel(x, y, w, h, color)
    display.round_rect(x, y, w, h, color or tui.theme.border)
    return bounds(x, y, w, h)
end

function tui.button(x, y, w, h, msg, color)
    color = color or tui.theme.accent
    local box = tui.panel(x, y, w, h, color)

    msg = fit(msg, w - 2)
    local tx = x + math.floor((w - unicode.len(msg)) / 2)
    local ty = y + math.floor(h / 2)

    display.text(tx, ty, msg, color)
    return box
end

function tui.radio(x, y, w, msg, selected, color)
    color = color or (selected and tui.theme.accent or tui.theme.text)
    local mark = selected and "(*) " or "( ) "
    display.text(x, y, fit(mark .. msg, w), color)
    return bounds(x, y, w, 1)
end

function tui.list(x, y, w, items, selected, spacing, accent, text)
    local rows = {}
    for i, msg in ipairs(items) do
        local row = y + (i - 1) * (spacing or 1)
        rows[i] = tui.radio(x, row, w, msg, i == selected,
            i == selected and accent or text)
    end
    return rows
end

function tui.progress(x, y, w, progress)
    display.progress(x, y, w, progress, tui.theme.accent, tui.theme.border)
    return bounds(x, y, w, 1)
end

function tui.dialog(x, y, w, h, title, msg, action)
    tui.panel(x, y, w, h)
    display.text(x + 2, y + 1, fit(title, w - 4), tui.theme.text)
    display.text(x + 2, y + 3, fit(msg, w - 4), tui.theme.muted)
    return tui.button(x + w - 12, y + h - 5, 10, 3, action or "OK")
end

return tui
