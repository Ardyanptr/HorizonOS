local bar = {}

function bar.draw(d)
    local g, t, active = d.g, d.theme, d.active()
    g.fill(1, 1, g.w, 1, t.bar)
    g.text(2, 1, "H", t.accent, t.bar)
    g.text(5, 1, active and active.name or "Horizon", t.text, t.bar)
    d.menus = {{x=1,y=1,w=4,h=1,name="H"}}
    local x = 14
    for _, name in ipairs({"File", "Edit", "View", "Go"}) do
        if x + #name < g.w - 5 then
            g.text(x, 1, name, t.muted, t.bar)
            table.insert(d.menus, {x=x,y=1,w=#name+1,h=1,name=name})
            x = x + #name + 2
        end
    end
    if g.w >= 62 then
        g.text(g.w - 23, 1, string.format("RAM %d KiB free", math.floor(computer.freeMemory()/1024)),
            t.muted, t.bar, 16)
    end
    local now = os and os.time and os.time() or d.time()
    g.text(g.w - 5, 1, string.format("%02d:%02d", math.floor(now/3600)%24,
        math.floor(now/60)%60), t.text, t.bar)
end

function bar.open(d, item)
    local active = d.active()
    local function open(name) return function() d.open(name) end end
    local menus = {
        H = {{"About HorizonOS",open("About")}, {"Settings",open("Settings")},
            {"Lock screen  F12",d.lock}, {"Log Out",d.logout}, {"Restart",function() d.power(true) end},
            {"Shut Down",function() d.power(false) end}},
        File = {{"Finder",open("Finder")}, {"New document",function() d.open("Editor","") end}, {"Terminal",open("Terminal")}},
        Edit = {{"Settings",open("Settings")}},
        View = {{"Add widgets",d.widgets.menu},{"Task Manager",open("Tasks")},{"Wallpaper",open("Settings")}},
        Go = {{"Horizon HD",function() d.open("Finder","/") end}, {"Trash",open("Trash")}}
    }
    local list = menus[item.name]
    if active then
        local extra = active.app.menus and active.app.menus[item.name]
        if extra then
            for i = #extra, 1, -1 do table.insert(list, 1, extra[i]) end
        end
        if item.name=="File" and d.wm.multiple[active.name] then
            table.insert(list, {"New window",function() d.open(active.name,nil,true) end})
        end
        if item.name == "File" then table.insert(list, {"Close",function() d.close(active) end}) end
        if item.name == "View" then
            table.insert(list, {"Minimize",function() d.minimize(active) end})
            table.insert(list, {"Zoom",function() d.zoom(active) end})
        end
    end
    if item.name == "Go" and active and active.app.menus and active.app.menus.Go then
        list = active.app.menus.Go
    end
    d.menu(item.x, 2, list)
end
return bar

