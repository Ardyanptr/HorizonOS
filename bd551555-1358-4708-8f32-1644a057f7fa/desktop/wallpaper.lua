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
    local columns = math.ceil(g.w/dx)
    return function(active)
        -- Visit only tiles in this damage rectangle or software strip.
        local left,top,right,bottom = g.bounds()
        local first = math.floor((left-1)/dx)
        local last = math.floor((right-1)/dx)
        local row = math.max(0,math.floor((top-2)/dy))
        for y = 2+row*dy, math.min(g.h-1,bottom), dy do
            local y1,y2 = math.max(top,y), math.min(bottom,y+dy-1)
            local covered = active and y1>=active.y and y2<active.y+active.h
            -- The four rounded corners still show the wallpaper.
            local inset = covered and (y1==active.y or y2==active.y+active.h-1) and 1 or 0
            for col=first,last do
                local x=1+col*dx
                if not covered or math.max(left,x)<active.x+inset
                    or math.min(right,x+dx-1)>=active.x+active.w-inset then
                    g.fill(x,y,dx,dy,tiles[row*columns+col+1])
                end
            end
            row=row+1
        end
    end
end
return wallpaper
