return function(d)
    local g,fs=d.g,d.fs
    local files=load_module("/desktop/files.lua")
    local path="/.horizon-widgets"
    local names={"Clock","Memory","Energy","Uptime","Apps"}
    local widgets,items={},{}
    local moving,dx,dy
    local function place(box,x,y)
        box.x=math.max(1,math.min(g.w-box.w+1,x))
        box.y=math.max(2,math.min(g.h-box.h,y))
    end
    local function add(id,x,y)
        local box={id=id,w=21,h=4}
        place(box,x,y)
        items[#items+1]=box
    end
    local function restore()
        if not fs.exists(path) then return end
        local data=files.read(fs,path,512)
        assert(data:sub(1,4)=="HW1\n","Invalid widget layout")
        local seen={}
        for id,x,y in data:gmatch("\n([1-5]) (%d+) (%d+)") do
            if not seen[id] then add(tonumber(id),tonumber(x),tonumber(y)) end
            seen[id]=true
        end
    end
    local readable=pcall(restore)
    local function save()
        if not readable then return d.dialog("Cannot read the saved widget layout") end
        local lines={"HW1"}
        for i,box in ipairs(items) do lines[i+1]=box.id.." "..box.x.." "..box.y end
        files.save(fs,path,table.concat(lines,"\n").."\n",true)
    end
    function widgets.sample()
        local active=d.active()
        for _,box in ipairs(items) do
            local previous,ratio=box.text,box.ratio
            local n=box.id
            if n==1 or n==4 then
                local s=n==1 and os and os.time and os.time() or d.time()
                local hours=math.floor(s/3600)
                box.text=string.format("%02d:%02d:%02d",n==1 and hours%24 or hours,math.floor(s/60)%60,math.floor(s)%60)
            elseif n==5 then
                local count=0
                for _,win in ipairs(d.windows) do if win.hidden then count=count+1 end end
                box.text=#d.windows.." open, "..count.." hidden"
            else
                local max,value
                if n==2 then
                    max=computer.totalMemory()
                    value=max-computer.freeMemory()
                else max,value=computer.maxEnergy(),computer.energy() end
                if max<=0 or max==math.huge then box.text="Unmetered" box.ratio=nil
                else
                    box.ratio=math.max(0,math.min(1,value/max))
                    box.text=math.floor(box.ratio*100).."% "..(n==2 and "used" or "remaining")
                end
            end
            if previous~=box.text or math.floor((ratio or 0)*19)~=math.floor((box.ratio or 0)*19) then
                if not active or box.x<=active.x or box.y<=active.y
                    or box.x+box.w>=active.x+active.w or box.y+box.h>=active.y+active.h then
                    d.invalidate(box)
                end
            end
        end
    end
    local function emptySpot()
        for col=g.w-21,1,-22 do
            for row=3,g.h-4,5 do
                local free=true
                for _,other in ipairs(items) do
                    if math.abs(other.x-col)<21 and math.abs(other.y-row)<4 then free=false break end
                end
                if free then return col,row end
            end
        end
        return 1,2
    end
    function widgets.menu()
        local list={}
        for id,name in ipairs(names) do
            local index
            for i,box in ipairs(items) do if box.id==id then index=i end end
            list[id]={(index and "Remove " or "Add ")..name,function()
                if index then d.invalidate(table.remove(items,index))
                else add(id,emptySpot()) end
                widgets.sample()
                save()
            end}
        end
        d.menu(2,2,list)
    end
    function widgets.draw()
        local t=d.theme
        for _,box in ipairs(items) do
            local x,y=box.x,box.y
            g.fill(x,y,box.w,box.h,t.panel)
            g.fill(x,y,box.w,1,t.side)
            g.text(x+1,y,names[box.id],t.accent,t.side)
            g.text(x+18,y,"x",t.muted,t.side)
            g.text(x+1,y+2,box.text or "",t.text,t.panel,19)
            if box.ratio then
                g.fill(x+1,y+3,19,1,t.side)
                local width=math.floor(box.ratio*19)
                if width>0 then g.fill(x+1,y+3,width,1,t.accent) end
            end
        end
    end
    function widgets.touch(x,y)
        for i=#items,1,-1 do
            local box=items[i]
            if g.inside(box,x,y) then
                if y==box.y and x>=box.x+18 then d.invalidate(table.remove(items,i)) save()
                else
                    moving,dx,dy=box,x-box.x,y-box.y
                    box.changed=false
                end
                return true
            end
        end
    end
    function widgets.input(event,x,y)
        if event=="touch" then moving=nil end
        if not moving or (event~="drag" and event~="drop") then return false end
        local box=moving
        d.invalidate(box)
        if x-dx~=box.x or y-dy~=box.y then box.changed=true end
        place(box,x-dx,y-dy)
        d.invalidate(box)
        if event=="drop" then
            moving=nil
            if box.changed then box.changed=nil save()
            elseif box.id==5 then d.open("Tasks") end
        end
        return true
    end
    function widgets.active() return #items>0 end
    widgets.sample()
    return widgets
end
