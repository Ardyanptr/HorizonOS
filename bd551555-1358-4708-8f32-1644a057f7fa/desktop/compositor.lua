local compositor = {}
local function compose(d, r)
    local g = d.g
    local active = d.active()
    -- The active window covers its own damage. Leave the four corners intact.
    if active and not d.chrome and r.x >= active.x and r.y >= active.y
        and r.x+r.w <= active.x+active.w and r.y+r.h <= active.y+active.h then
        d.window.draw(d, active, true)
        if d.popup then d.popup.draw() end
        return
    end
    if r.y == 1 then d.bar.draw(d) end
    if r.y < g.h and r.y + r.h > 2 then
        d.wall()
        d.widgets.draw()
        for _, w in ipairs(d.windows) do
            if not w.hidden and w.x < r.x+r.w and w.x+w.w > r.x
                and w.y < r.y+r.h and w.y+w.h > r.y then
                d.window.draw(d, w, w == d.active())
            end
        end
    end
    if r.y + r.h > g.h then d.taskbar.draw(d) end
    if d.popup then d.popup.draw() end
end
function compositor.paint(d, region)
    d.g.render(region, compose, d)
end
return compositor
