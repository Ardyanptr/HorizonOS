local display = {}

local gpu = component.proxy(component.list("gpu")())
local screen = component.list("screen")()

gpu.bind(screen, true)

display.width, display.height = gpu.maxResolution()

gpu.setResolution(display.width, display.height)

function display.clear(color)
    gpu.setBackground(color or 0x000000)
    gpu.fill(1, 1, display.width, display.height, " ")
end

function display.fill(x, y, w, h, color)
    gpu.setBackground(color)
    gpu.fill(x, y, w, h, " ")
end

function display.background(color)
    gpu.setBackground(color)
end

function display.erase(x, y, w, h)
    gpu.fill(x, y, w, h, " ")
end

function display.scroll(rows)
    rows = rows or 1
    gpu.copy(1, 1+rows, display.width, display.height-rows, 0, -rows)
    display.erase(1, display.height-rows+1, display.width, rows)
end

function display.text(x, y, text, color)
    gpu.setForeground(color or 0xFFFFFF)
    gpu.set(x, y, text)
end

function display.center(y, text, color)
    local x = math.floor((display.width - unicode.len(text)) / 2) + 1
    display.text(x, y, text, color)
end

function display.progress(x, y, w, progress, color, track)
    progress = math.max(0, math.min(1, progress))

    gpu.setForeground(track or 0x263343)
    gpu.fill(x, y, w, 1, "━")

    local filled = math.floor(w * progress)

    if filled > 0 then
        gpu.setForeground(color or 0x60A5FA)
        gpu.fill(x, y, filled, 1, "━")
    end
end

function display.pixel(x, y, color)
    local row = math.ceil(y / 2)
    local char, fg, bg = gpu.get(x, row)

    if char ~= "▀" then
        fg = bg
    end

    if y % 2 == 1 then
        fg = color
    else
        bg = color
    end

    gpu.setForeground(fg)
    gpu.setBackground(bg)
    gpu.set(x, row, "▀")
end

function display.logo(x, y, w, h, color)
    color = color or 0x60A5FA

    for py = 0, h - 1 do
        for px = 0, w - 1 do
            local u = px / (w - 1)
            local v = py / (h - 1)

            local radius = math.sqrt(
                ((u - 0.5) / 0.25)^2 +
                ((v - 0.55) / 0.5)^2
            )

            local arc = v <= 0.55
                and math.abs(radius - 1) < 0.09

            local line1 = math.abs(v - 0.55) < 0.035
            local line2 = math.abs(v - 0.75) < 0.035
                and math.abs(u - 0.5) < 0.33
            local line3 = math.abs(v - 0.95) < 0.035
                and math.abs(u - 0.5) < 0.16

            if arc or line1 or line2 or line3 then
                display.pixel(x + px, y + py, color)
            end
        end
    end
end

function display.round_rect(x, y, w, h, color)
    gpu.setForeground(color or 0xFFFFFF)

    gpu.set(x, y, "╭" .. string.rep("─", w - 2) .. "╮")

    gpu.fill(x, y + 1, 1, h - 2, "│")
    gpu.fill(x + w - 1, y + 1, 1, h - 2, "│")

    gpu.set(x, y + h - 1,
        "╰" .. string.rep("─", w - 2) .. "╯")
end

-- Only release the desktop's own video memory.
local buffer

function display.releaseBuffer()
    if not buffer then return end
    pcall(gpu.setActiveBuffer, 0)
    pcall(gpu.freeBuffer, buffer)
    buffer = nil
end

function display.allocateBuffer()
    if not (gpu.allocateBuffer and gpu.setActiveBuffer and gpu.bitblt and gpu.freeBuffer) then
        return false
    end
    local ok, id = pcall(gpu.allocateBuffer, display.width, display.height)
    if not ok or type(id) ~= "number" or id <= 0 then return false end
    buffer = id
    local switched, previous = pcall(gpu.setActiveBuffer, id)
    if not switched or not previous then
        display.releaseBuffer()
        return false
    end
    return true
end

function display.present(x, y, w, h)
    local ok, result = pcall(gpu.bitblt, 0, x, y, w, h, buffer, x, y)
    return ok and result
end

return display
