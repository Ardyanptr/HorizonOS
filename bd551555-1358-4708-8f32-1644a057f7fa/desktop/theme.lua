return function(light)
    local t = {
        bar = 0x151923, panel = 0x202530, side = 0x191E28, dock = 0x252B38,
        text = 0xF1F5F9, muted = 0xA4B3C7, accent = 0x74B6FF, selected = 0x28496D,
        close = 0xFF5F57, minimize = 0xFEBC2E, maximize = 0x28C840
    }
    if light then
        t.bar, t.panel, t.side, t.dock = 0xDFE7F3, 0xF5F7FC, 0xE6EBF4, 0xD5DDEA
        t.text, t.muted, t.accent, t.selected = 0x192436, 0x48576C, 0x1257AC, 0xBDD9FD
    end
    t.light = light
    t.shadow = light and 0x94A3B8 or 0x101421
    return t
end
