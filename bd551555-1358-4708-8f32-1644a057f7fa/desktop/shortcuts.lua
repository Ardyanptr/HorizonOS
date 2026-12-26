return function(d)
    local files=load_module("/desktop/files.lua")
    local g,fs=d.g,d.fs
    local path="/.horizon-layout"
    local layout={items={},pins={},snap=true}
    local selected,held,last,clicked
    local overflow={}
    local width,height=10,4
    local names={"Finder","Terminal","Editor","Settings","Browser","Store","Tasks",
        "Words","Sheets","Slides","Paint","Cut","Mesh","Rally","Physics","About","Trash"}
    layout.names=names
    local allowed={}
    for _,name in ipairs(names) do allowed[name]=true end

    local function place(box,x,y,snap)
        if snap then
            x=2+math.floor((x-2+5)/11)*11
            y=3+math.floor((y-3+2)/5)*5
        end
        box.x=math.max(1,math.min(g.w-width+1,x))
        box.y=math.max(2,math.min(g.h-height,y))
    end
    local function free(box)
        for _,other in ipairs(layout.items) do
            if box~=other and math.abs(box.x-other.x)<width and math.abs(box.y-other.y)<height then return false end
        end
        return true
    end
    local function vacant(box)
        for x=2,g.w-width+1,11 do
            for y=3,g.h-height,5 do
                box.x,box.y=x,y
                if free(box) then return true end
            end
        end
    end
    local function find(name)
        for i,box in ipairs(layout.items) do if box.name==name then return i end end
    end
    local function add(name,x,y)
        if not allowed[name] or find(name) then return false end
        local box={name=name,w=width,h=height}
        if x and y then place(box,x,y,false) end
        if not x or not y or not free(box) then
            if not vacant(box) then return false end
        end
        overflow[name]=nil
        layout.items[#layout.items+1]=box
        d.invalidate(box)
        return true
    end
    local function restore()
        if not fs.exists(path) then
            layout.pins={"Finder","Terminal","Browser"}
            for _,name in ipairs({"Finder","Terminal","Editor","Settings","Trash"}) do add(name) end
            return
        end
        local data=files.read(fs,path,2048)
        layout.snap=assert(data:match("^HDL1 ([01])\n"))=="1"
        local pinned={}
        for line in data:gmatch("[^\n]+") do
            local name,x,y=line:match("^I (%a+) (%d+) (%d+)$")
            local pin=line:match("^P (%a+)$")
            if pin and allowed[pin] and not pinned[pin] then
                layout.pins[#layout.pins+1]=pin
                pinned[pin]=true
            elseif name and allowed[name] and not find(name) then
                if not add(name,tonumber(x),tonumber(y)) then overflow[name]=line end
            end
        end
    end
    local readable=pcall(restore)
    function layout.save()
        if not readable then return d.dialog("Layout unreadable. Changes are temporary.") end
        local lines={layout.snap and "HDL1 1" or "HDL1 0"}
        for _,name in ipairs(layout.pins) do lines[#lines+1]="P "..name end
        for _,box in ipairs(layout.items) do
            lines[#lines+1]="I "..box.name.." "..box.x.." "..box.y
        end
        for name,line in pairs(overflow) do if not find(name) then lines[#lines+1]=line end end
        local ok,err=pcall(files.save,fs,path,table.concat(lines,"\n").."\n",true)
        if not ok then d.dialog("Layout not saved: "..tostring(err)) end
    end
    function layout.create(name)
        if not add(name) then return d.dialog("Shortcut exists or desktop is full") end
        layout.save()
    end
    function layout.remove(name)
        local i=find(name)
        if not i then return end
        local box=table.remove(layout.items,i)
        if selected==box then selected=nil end
        if last==box then last=nil end
        d.invalidate(box)
        layout.save()
    end
    function layout.arrange()
        local old=layout.items
        layout.items={}
        selected,last=nil,nil
        for _,box in ipairs(old) do
            d.invalidate(box)
            if not add(box.name) then overflow[box.name]="I "..box.name.." "..box.x.." "..box.y end
        end
        layout.save()
    end
    local function picker()
        local items={}
        for _,name in ipairs(names) do
            if not find(name) then items[#items+1]={name,function() layout.create(name) end} end
        end
        if #items==0 then return d.dialog("All shortcuts are present") end
        d.menu(2,2,items)
    end
    function layout.draw(active)
        local l,t,r,b=g.bounds()
        local theme=d.theme
        for _,box in ipairs(layout.items) do
            local x,y=box.x,box.y
            local left,top=math.max(l,x),math.max(t,y)
            local right,bottom=math.min(r,x+width-1),math.min(b,y+height-1)
            local covered=active and left>=active.x and right<active.x+active.w
                and top>=active.y and bottom<active.y+active.h
                and ((left>active.x and right<active.x+active.w-1)
                    or (top>active.y and bottom<active.y+active.h-1))
            if not covered and left<=right and top<=bottom then
                local bg=selected==box and theme.selected or theme.side
                local icon=d.icons.get(box.name)
                local ink=d.icons.color(box.name,theme)
                for i=1,3 do g.text(x+2,y+i-1,icon[i],ink,bg) end
                local label=" "..box.name.." "
                g.text(x+math.floor((width-#label)/2),y+3,label,theme.text,bg)
            end
        end
    end
    function layout.touch(x,y,button)
        local target
        for _,box in ipairs(layout.items) do if g.inside(box,x,y) then target=box break end end
        if selected then d.invalidate(selected) end
        selected=target
        if target then d.invalidate(target) end
        if button==1 then
            last=nil
            if target then
                d.menu(x,y,{{"Open",function() d.open(target.name) end},
                    {"Remove shortcut",function() layout.remove(target.name) end}})
            else
                d.menu(x,y,{{"New shortcut",picker},{"Auto arrange",layout.arrange},
                    {layout.snap and "Snap to grid: on" or "Snap to grid: off",function()
                        layout.snap=not layout.snap
                        if layout.snap then layout.arrange() else layout.save() end
                    end},{"Widgets",d.widgets.menu},{"Settings",function() d.open("Settings") end}})
            end
        elseif target and target==last and d.time()-clicked<=0.45 then
            last=nil
            d.open(target.name)
        elseif target then
            last,clicked=target,d.time()
            held={box=target,x=target.x,y=target.y,dx=x-target.x,dy=y-target.y}
        else last=nil end
    end
    function layout.dragging() return held and held.moved end
    function layout.input(event,x,y)
        if event=="touch" then held=nil end
        if not held or (event~="drag" and event~="drop") then return false end
        local box=held.box
        if event=="drag" or held.moved then
            held.moved=true
            last=nil
            d.invalidate(box)
            place(box,x-held.dx,y-held.dy,event=="drop" and layout.snap)
            if event=="drop" then
                if not free(box) then box.x,box.y=held.x,held.y end
                if box.x~=held.x or box.y~=held.y then layout.save() end
            end
            d.invalidate(box)
        end
        if event=="drop" then held=nil end
        return true
    end
    return layout
end
