-- Text and fills are clipped to the current damage rectangle.
return function(display, memory, forceSoftware)
    local g = {w = display.width, h = display.height}
    local left, top, right, bottom = 1, 1, g.w, g.h
    local background
    local software
    local function fallback()
        display.releaseBuffer()
        background = nil
        software = load_module("/desktop/scanlines.lua")(display,memory)
    end
    if forceSoftware or not display.allocateBuffer() then fallback() end
    function g.renderer() return software and "Software" or "GPU" end

    function g.trim()
        if software then software.trim() end
    end

    function g.render(r, draw, d)
        if not software then
            g.clip(r.x,r.y,r.w,r.h)
            draw(d,r)
            if display.present(r.x,r.y,r.w,r.h) then return end
            fallback()
            r = {x=1,y=1,w=g.w,h=g.h}
        end
        local step = software.capacity()
        for y=r.y,r.y+r.h-1,step do
            local count = math.min(step,r.y+r.h-y)
            software.begin(y,count)
            g.clip(r.x,y,r.w,count)
            draw(d,r)
            software.flush(r.x,y,r.w,count)
        end
    end
    function g.clip(x, y, w, h)
        left, top = math.max(1, x), math.max(1, y)
        right, bottom = math.min(g.w, x + w - 1), math.min(g.h, y + h - 1)
    end
    function g.bounds() return left, top, right, bottom end
    function g.fill(x, y, w, h, color)
        local r, b = math.min(right, x + w - 1), math.min(bottom, y + h - 1)
        x, y = math.max(left, x), math.max(top, y)
        if x > r or y > b then return end
        if software then return software.fill(x,y,r-x+1,b-y+1,color) end
        if background == color then
            display.erase(x, y, r - x + 1, b - y + 1)
        else
            display.fill(x, y, r - x + 1, b - y + 1, color)
            background = color
        end
    end
    function g.text(x, y, msg, fg, bg, limit)
        if y < top or y > bottom or x > right then return end
        local last = math.min(limit or g.w, right - x + 1)
        local first = math.max(1, left - x + 1)
        if last < first then return end
        msg = unicode.sub(msg, first, last)
        if msg == "" then return end
        if software then return software.text(x+first-1,y,msg,fg,bg) end
        if bg ~= background then display.background(bg) background = bg end
        display.text(x + first - 1, y, msg, fg)
    end
    function g.panel(x, y, w, h, color)
        g.fill(x + 1, y, w - 2, h, color)
        g.fill(x, y + 1, 1, h - 2, color)
        g.fill(x + w - 1, y + 1, 1, h - 2, color)
    end
    function g.inside(box, x, y)
        return x >= box.x and y >= box.y and x < box.x + box.w and y < box.y + box.h
    end
    return g
end
