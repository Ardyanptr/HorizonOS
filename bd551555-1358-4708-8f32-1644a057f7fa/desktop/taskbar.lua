local taskbar = {}
local apps = {"Finder","Terminal","Editor","Settings","Trash","Browser","Store","About","Office >","Paint","Tasks"}
local pinned = {Finder=true,Terminal=true,Browser=true}
local office = {"Sheets","Words","Slides"}
local studio = {"Rally","Physics","Mesh","Cut"}
local short = {Finder="Files",Terminal="Term",Browser="Web",Settings="Prefs",Editor="Edit",Sheets="Sheet"}

function taskbar.start(d)
    local items = {}
    for _, name in ipairs(apps) do
        if name=="Office >" then
            items[#items+1]={name,function()
                local list={}
                for _,app in ipairs(office) do
                    list[#list+1]={app,function() d.open(app) end}
                end
                d.menu(1,d.g.h-6,list)
            end}
        else
            items[#items+1] = {name=="Tasks" and "Task Manager" or name,function() d.open(name) end}
        end
    end
    items[#items+1] = {"Games & Studio >",function()
        local list={}
        for _,name in ipairs(studio) do
            list[#list+1]={name,function() d.open(name) end}
        end
        d.menu(1,d.g.h-6,list)
    end}
    if d.g.h>=14 then items[#items+1] = {"Log Out",d.logout} end
    d.menu(1,d.g.h-#items-2,items)
end

function taskbar.draw(d)
    local g,t = d.g,d.theme
    local names = {"Finder","Terminal","Browser"}
    for _, name in ipairs(apps) do
        if not pinned[name] and d.apps[name] then names[#names+1] = name end
    end
    for _,name in ipairs(office) do
        if d.apps[name] then names[#names+1]=name end
    end
    if d.apps.Lua then names[#names+1]="Lua" end
    for _,name in ipairs(studio) do
        if d.apps[name] then names[#names+1]=name end
    end
    local x = 9
    local width = math.min(12,math.floor((g.w-8)/#names))
    g.fill(1,g.h,g.w,1,t.bar)
    g.text(1,g.h," Start ",t.panel,t.accent)
    d.targets = {{x=1,y=g.h,w=7,h=1,name="Start"}}
    for _, name in ipairs(names) do
        local win = d.apps[name]
        local active = win and win == d.active()
        local bg = active and t.selected or t.bar
        local label = name
        if #label > width-2 then label = short[name] or name end
        g.fill(x,g.h,width,1,bg)
        g.text(x,g.h,active and ">" or (win and "-" or " "),t.accent,bg)
        g.text(x+1,g.h,label,win and t.text or t.muted,bg,math.min(width-1,math.max(2,width-2)))
        d.targets[#d.targets+1] = {x=x,y=g.h,w=width,h=1,name=name}
        x = x+width
    end
    if d.options.lowPower and x <= g.w-4 then g.text(g.w-3,g.h,"Eco",t.accent,t.bar) end
end

function taskbar.click(d,item)
    if item.name=="Start" then return taskbar.start(d) end
    local win = d.apps[item.name]
    if win and win==d.active() then d.minimize(win) else d.open(item.name) end
end
return taskbar
