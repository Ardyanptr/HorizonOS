local taskbar={}
local short={Terminal="Term",Settings="Prefs",Browser="Web",Physics="Phys"}

local function pinIndex(d,name)
    for i,pin in ipairs(d.layout.pins) do if pin==name then return i end end
end

function taskbar.pin(d,name)
    local pins=d.layout.pins
    local index=pinIndex(d,name)
    if index then table.remove(pins,index) else pins[#pins+1]=name end
    d.layout.save()
    d.chrome=true
end

local function launch(d,name)
    if name=="Lua" and not d.apps.Lua then return d.open("Finder","/home/Apps") end
    d.open(name)
end

function taskbar.start(d)
    local items={}
    for _,name in ipairs(d.layout.names) do
        items[#items+1]={name=="Tasks" and "Task Manager" or name,function() launch(d,name) end,name}
    end
    items[#items+1]={"Lua files",function() launch(d,"Lua") end,"Lua"}
    items[#items+1]={"Log Out",d.logout}
    d.menu(1,d.g.h-#items-2,items)
end

function taskbar.context(d,x)
    d.menu(x,d.g.h-5,{
        {"Pin / Unpin",function()
            local choices={}
            for _,name in ipairs(d.layout.names) do
                local label=pinIndex(d,name) and "- "..name or "+ "..name
                choices[#choices+1]={label,function() taskbar.pin(d,name) end}
            end
            d.menu(x,2,choices)
        end},
        {"Task Manager",function() d.open("Tasks") end},
        {"Settings",function() d.open("Settings") end}
    })
end

local function groups(d)
    local list,lookup={},{}
    local function add(name)
        local group=lookup[name]
        if not group then
            group={name=name,count=0}
            list[#list+1]=group
            lookup[name]=group
        end
        return group
    end
    for _,name in ipairs(d.layout.pins) do add(name) end
    for _,w in ipairs(d.windows) do
        local group=add(w.name)
        group.count=group.count+1
    end
    return list
end

function taskbar.draw(d)
    local g,t=d.g,d.theme
    local list=groups(d)
    local active=d.active()
    local space=g.w-8-(d.options.lowPower and 4 or 0)
    local slots=math.max(1,math.floor(space/7))
    local width=math.min(12,math.floor(space/math.max(1,math.min(slots,#list))))
    g.fill(1,g.h,g.w,1,t.bar)
    g.text(1,g.h," Start ",t.panel,t.accent)
    d.targets={{x=1,y=g.h,w=7,h=1,name="Start"}}
    local x=9
    for i,item in ipairs(list) do
        local overflow=i==slots and #list>slots
        local name=item.name
        local current=active and active.name==name
        local bg=current and t.selected or t.bar
        item.x,item.y,item.w,item.h=x,g.h,width,1
        d.targets[#d.targets+1]=item
        if overflow then
            item.more={}
            for j=i,#list do
                local other=list[j]
                other.x=x
                item.more[#item.more+1]={other.name,function() taskbar.click(d,other,1,true) end}
            end
            g.text(x,g.h," More +",t.accent,t.bar,width)
            break
        end
        if current then g.fill(x,g.h,width,1,bg) end
        local indicator=item.count>1 and tostring(math.min(item.count,9)) or item.count==1 and "+" or " "
        g.text(x,g.h,d.icons.get(name)[2],current and t.text or d.icons.color(name,t),bg)
        local label=#name>width-6 and short[name] or name
        g.text(x+5,g.h,indicator..label,item.count>0 and t.text or t.muted,bg,width-5)
        x=x+width
    end
    if d.options.lowPower then g.text(g.w-3,g.h,"Eco",t.accent,t.bar) end
end

function taskbar.click(d,item,button,expanded)
    if item.name=="Start" then
        if button==1 then return taskbar.context(d,item.x) end
        return taskbar.start(d)
    end
    if item.more and not expanded then return d.menu(item.x,2,item.more) end
    local name=item.name
    local win=d.apps[name]
    if button==1 or item.count>1 then
        local actions={}
        for i=#d.windows,1,-1 do
            local w=d.windows[i]
            if w.name==name then
                local label=(w.hidden and "- " or w==d.active() and "> " or "  ")..w.id.." "..(w.title or name)
                actions[#actions+1]={label,function() d.focus(w) end}
            end
        end
        if not win then actions[#actions+1]={"Open",function() launch(d,name) end} end
        if win and d.wm.multiple[name] then
            actions[#actions+1]={"New window",function() d.open(name,nil,true) end}
        end
        if name~="Lua" then
            actions[#actions+1]={pinIndex(d,name) and "Unpin" or "Pin",function() taskbar.pin(d,name) end}
            actions[#actions+1]={"Create shortcut",function() d.layout.create(name) end}
        end
        if win then
            actions[#actions+1]={"Minimize",function() d.minimize(win) end}
            actions[#actions+1]={"Close",function() d.close(win) end}
        end
        return d.menu(item.x,d.g.h-#actions-2,actions)
    end
    if win and win==d.active() then d.minimize(win) else launch(d,name) end
end

return taskbar
