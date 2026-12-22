local wallpaper = {}
wallpaper.names = {"Aurora", "Midnight", "Ocean", "Sunset", "Graphite"}
local colors = {
    {0x0F172A, 0x312E81, 0x0369A1, 0x7C3AED},
    {0x030712, 0x1E1B4B, 0x172554, 0x4338CA},
    {0x082F49, 0x155E75, 0x0284C7, 0x14B8A6},
    {0x38154B, 0x9D174D, 0xC24165, 0xFB923C},
    {0x111827, 0x252D3C, 0x475569, 0x64748B}
}

local function mix(a, b, t)
    local c = 0
    for shift = 0, 16, 8 do
        local scale = 2^shift
        local p, q = math.floor(a / scale) % 256, math.floor(b / scale) % 256
        c = c + math.floor(p + (q - p) * t + 0.5) * scale
    end
    return c
end

function wallpaper.tint(index, surface)
    local c = colors[index]
    return mix(surface, mix(c[3],c[4],0.5), 0.18)
end

function wallpaper.build(g, index)
    local c, tiles = colors[index], {}
    local dx, dy = math.ceil(g.w / 22), math.ceil(g.h / 16)
    for y = 2, g.h, dy do
        local t = (y - 2) / (g.h - 2)
        local a, b = mix(c[1], c[3], t), mix(c[2], c[4], t)
        for x = 1, g.w, dx do
            local u = (x - 1) / (g.w - 1)
            tiles[#tiles + 1] = mix(a, b, u + 0.12 * math.sin(u * math.pi) * math.sin(5 * t + u))
        end
    end
    return function()
        local i = 1
        for y = 2, g.h, dy do
            for x = 1, g.w, dx do
                g.fill(x, y, dx, dy, tiles[i])
                i = i + 1
            end
        end
    end
end
return wallpaper
