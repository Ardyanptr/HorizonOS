local window = {}

function window.bounds(d, w)
    if w.normal then
        w.x, w.y, w.w, w.h = (table.unpack or unpack)(w.normal)
        w.normal = nil
    else
        w.normal = {w.x, w.y, w.w, w.h}
        w.x, w.y, w.w, w.h = 1, 2, d.g.w, d.g.h - 2
    end
end

function window.draw(d, w, active)
    local g, t = d.g, d.theme
    local x, y, width, height = w.x, w.y, w.w, w.h
    local bar = active and t.bar or t.side
    g.panel(x, y, width, height, t.panel)
    if not w.normal then
        g.fill(x+width-1,y+1,1,height-2,t.shadow)
        g.fill(x+1,y+height-1,width-2,1,t.shadow)
    end
    g.fill(x + 1, y, width - 2, 1, bar)
    for i, color in ipairs({t.close, t.minimize, t.maximize}) do
        g.text(x + 2 * i, y, unicode.char(9679), color, bar)
    end
    local title = w.title or w.name
    g.text(x + math.max(9, math.floor((width - #title) / 2)), y, title,
        active and t.text or t.muted, bar, width - 11)
    local view = {w = width - 2, h = height - 2}
    function view.text(a, b, msg, fg, bg, limit)
        if b < 1 or b > view.h or a < 1 then return end
        g.text(x + a, y + b, msg, fg or t.text, bg or t.panel,
            math.min(limit or width, view.w - a + 1))
    end
    function view.fill(a, b, c, e, color)
        g.fill(x + a, y + b, math.min(c, view.w - a + 1), math.min(e, view.h - b + 1), color)
    end
    w.app.draw(view, t)
end

return window

