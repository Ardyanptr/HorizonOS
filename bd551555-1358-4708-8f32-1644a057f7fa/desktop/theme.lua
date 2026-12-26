return function(light)
    local t = {
        bar = 0x151923, panel = 0x202530, side = 0x191E28,
        text = 0xF1F5F9, muted = 0xA4B3C7, accent = 0x74B6FF, selected = 0x28496D,
        close = 0xFF5F57, minimize = 0xFEBC2E, maximize = 0x28C840
    }
    if light then
        t.bar, t.panel, t.side = 0xDFE7F3, 0xF5F7FC, 0xE6EBF4
        t.text, t.muted, t.accent, t.selected = 0x192436, 0x48576C, 0x1257AC, 0xBDD9FD
    end
    t.padding,t.gap=2,1
    t.toolbar=t.side
    t.mint=light and 0x136D68 or 0x76DFCA
    t.gold=light and 0x8A510B or 0xF5C379
    t.title,t.inactive=t.selected,t.bar
    t.light = light
    t.shadow = light and 0x94A3B8 or 0x101421
    return t
end
