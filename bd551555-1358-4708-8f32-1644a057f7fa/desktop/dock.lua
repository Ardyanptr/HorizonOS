local dock = {}
local icons = load_module("/desktop/icons.lua")
function dock.draw(d)
    local g, t = d.g, d.theme
    local width = g.w >= 65 and 10 or 7
    local left = math.floor((g.w - width * #icons - 2) / 2) + 1
    local y = g.h - 2
    g.panel(left, y, width * #icons + 2, 3, t.dock)
    d.targets = {}
    for i, item in ipairs(icons) do
        local name, glyph, color = item[1], item[2], item[3]
        local x = left + 1 + (i - 1) * width
        local app = d.apps[name]
        local bg = app and app == d.active() and t.selected or t.dock
        g.fill(x, y + 1, width, 1, bg)
        local center = x + math.floor(width / 2)
        if g.h >= 25 then
            g.fill(center-2,y,5,1,color)
            g.text(center-1,y,glyph,0x10151D,color)
            g.text(center-2,y,unicode.char(9604),color,t.dock)
            g.text(center+2,y,unicode.char(9604),color,t.dock)
        else
            g.text(center-1,y,glyph,0x10151D,color)
        end
        local label = width == 7 and (item[4] or name) or name
        g.text(x + math.floor((width - #label) / 2), y + 1, label, t.text, bg)
        if app then g.text(x + math.floor(width / 2), y + 2, unicode.char(9679), t.accent, t.dock) end
        d.targets[i] = {x=x, y=y, w=width, h=3, name=name}
    end
end
return dock

