local window = {}

function window.draw(d, w, active)
    local g, t = d.g, d.theme
    local x, y, width, height = w.x, w.y, w.w, w.h
    local bar = active and t.title or t.inactive
    g.panel(x, y, width, height, t.panel)
    if not w.normal then
        g.fill(x+width-1,y+1,1,height-2,t.shadow)
        if not w.grip or #w.grip~=width-2 then w.grip=string.rep(" ",width-3).."/" end
        g.text(x+1,y+height-1,w.grip,active and t.accent or t.muted,t.shadow)
    end
    g.fill(x + 1, y, width - 2, 1, bar)
    g.text(x+2,y,w.normal and "x - =" or "x - +",active and t.accent or t.muted,bar)
    local title = w.title or w.name
    g.text(x + math.max(9, math.floor((width - #title) / 2)), y, title,
        active and t.text or t.muted, bar, width - 11)
    local view = {w = width - 2, h = height - 2,ui=d.ui}
    function view.text(a, b, msg, fg, bg, limit)
        if b < 1 or b > view.h or a < 1 then return end
        g.text(x + a, y + b, msg, fg or t.text, bg or t.panel,
            math.min(limit or width, view.w - a + 1))
    end
    function view.fill(a, b, c, e, color)
        local left,top=math.max(1,a),math.max(1,b)
        local right,bottom=math.min(view.w+1,a+c),math.min(view.h+1,b+e)
        if right>left and bottom>top then g.fill(x+left,y+top,right-left,bottom-top,color) end
    end
    w.app.draw(view, t)
end

return window

