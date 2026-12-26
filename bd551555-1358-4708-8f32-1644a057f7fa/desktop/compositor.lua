local compositor = {}
local function compose(d, r)
    local g = d.g
    local left,top,right,bottom = g.bounds()
    local popup = d.popup
    if popup and left>=popup.x and right<popup.x+popup.w
        and top>=popup.y and bottom<popup.y+popup.h then
        return popup.draw()
    end
    local active = d.active()
    -- The active window covers its own damage. Leave the four corners intact.
    if active and not d.chrome and r.x >= active.x and r.y >= active.y
        and r.x+r.w <= active.x+active.w and r.y+r.h <= active.y+active.h then
        d.window.draw(d, active, true)
        if d.popup then d.popup.draw() end
        return
    end
    if top == 1 then d.bar.draw(d) end
    if top < g.h and bottom >= 2 then
        d.wall(active)
        d.layout.draw(active)
        d.widgets.draw()
        for _, w in ipairs(d.windows) do
            if not w.hidden and w.x <= right and w.x+w.w > left
                and w.y <= bottom and w.y+w.h > top then
                d.window.draw(d, w, w == active)
            end
        end
    end
    if bottom == g.h then d.taskbar.draw(d) end
    if d.popup then d.popup.draw() end
end
function compositor.paint(d, region)
    d.g.render(region, compose, d)
end
return compositor
