-- Shared live view for the shell, Terminal and Task Manager.
return function(mode,d,w)
    local app={}
    local rows,history={},{}
    local selected,first,sort=1,1,"ID"
    local now,used,total,energy,capacity
    local manager=mode=="Tasks"
    local interactive=mode~="top"
    local function duration(t)
        return string.format("%02d:%02d:%02d",math.floor(t/3600),math.floor(t/60)%60,math.floor(t)%60)
    end
    function app.sample()
        local id=rows[selected] and rows[selected].id
        now=computer.uptime()
        total=computer.totalMemory()
        used=total-computer.freeMemory()
        energy,capacity=computer.energy(),computer.maxEnergy()
        history[#history+1]=used/total
        if #history>80 then table.remove(history,1) end
        rows={}
        if d then
            for id,p in d.processes.list() do
                local win=d.wm and d.wm.byId[id] or d.apps[p.name]
                if p.thread then
                    rows[#rows+1]={id=id,name=p.name,state=p.state,since=p.started,background=true}
                elseif win and win.id==id then
                    local state=win.hidden and "Hidden" or win==d.active() and "Active" or "Open"
                    rows[#rows+1]={id=id,name=p.name,state=state,dirty=win.app.dirty,since=p.started}
                end
            end
        else
            rows={{id=0,name="Kernel",state="Running",since=0},
                {id=1,name="Shell",state="Active",since=nil}}
        end
        table.sort(rows,function(a,b)
            if sort=="Name" then return a.name<b.name end
            if sort=="State" and a.state~=b.state then return a.state<b.state end
            return a.id<b.id
        end)
        for i,row in ipairs(rows) do if row.id==id then selected=i end end
        selected=math.max(1,math.min(#rows,selected))
    end
    local function cycle()
        sort=sort=="ID" and "Name" or sort=="Name" and "State" or "ID"
        app.sample()
    end
    local function action(which)
        local row=rows[selected]
        if row and row.background and which=="close" then
            d.processes.stop(row.id,"Cancelled in Task Manager")
            return app.sample()
        end
        local target=d and row and d.wm.byId[row.id]
        if not target or target.id~=row.id then return end
        if which=="focus" then d.focus(target)
        elseif which=="hide" then d.minimize(target)
        elseif which=="close" then d.close(target) end
        app.sample()
        d.invalidate(w)
    end
    local function move(delta) selected=math.max(1,math.min(#rows,selected+delta)) end
    function app.scroll(delta) move(-delta) end
    function app.key(c,k)
        if not manager and (c==113 or c==81 or c==3 or k==1) then return true end
        if k==200 then move(-1)
        elseif k==208 then move(1)
        elseif c==115 then cycle()
        elseif manager and k==28 then action("focus")
        elseif manager and k==211 then action("close")
        elseif manager and c==109 then action("hide") end
    end
    local body
    function app.touch(x,y)
        if not manager then return end
        if y==w.h-2 then
            if x<=8 then action("focus") elseif x<=15 then action("hide")
            elseif x<=24 then action("close") else cycle() end
        elseif y==body-1 then cycle()
        elseif y>=body and rows[first+y-body] then selected=first+y-body end
    end
    local function meter(label,value,max,width)
        local n=math.max(3,width-15)
        if max<=0 or max==math.huge then return label.."   Unmetered" end
        local ratio=math.min(1,math.max(0,value/max))
        local fill=math.floor(ratio*n+.5)
        return string.format("%-5s [%s%s] %3d%%",label,string.rep("|",fill),string.rep(".",n-fill),math.floor(ratio*100))
    end
    function app.draw(v,t)
        local title=manager and "Task Manager" or mode
        v.fill(1,1,v.w,1,t.side)
        v.text(2,1,title.."   Up "..duration(now).."   "..#rows..(d and " apps" or " tasks"),t.accent,t.side)
        local memory=string.format("RAM %d/%d KiB",math.floor(used/1024),math.floor(total/1024))
        if not interactive then
            v.text(2,2,memory.."   "..math.floor(100*used/total).."% used  "..sort,t.text)
            body=4
        else
            v.text(2,2,meter("RAM",used,total,v.w-2),t.accent)
            v.text(2,3,meter("Power",energy,capacity,v.w-2),t.text)
            if mode~="btop" then v.text(2,4,memory.."  Sort "..sort,t.muted) end
            body=6
        end
        if mode=="btop" and v.h>=9 then
            v.text(2,4,memory.."  RAM history",t.muted)
            local height=math.min(4,v.h-8)
            local width=math.min(v.w-2,#history)
            for y=1,height do
                local line={}
                for x=1,width do
                    local level=history[#history-width+x]*height
                    local intensity=math.floor(math.max(0,math.min(1,level-height+y))*8)+1
                    line[x]=(" .:-=+*#@"):sub(intensity,intensity)
                end
                v.text(2,4+y,table.concat(line),t.accent)
            end
            body=body+height
        end
        v.fill(1,body-1,v.w,1,t.side)
        v.text(2,body-1," ID  Name         State    Age",t.muted,t.side)
        local count=math.max(1,v.h-body)
        first=math.max(1,math.min(first,selected,math.max(1,#rows-count+1)))
        first=math.max(first,selected-count+1)
        for i=first,math.min(first+count-1,#rows) do
            local row=rows[i]
            local bg=i==selected and t.selected or t.panel
            local y=body+i-first
            v.fill(1,y,v.w,1,bg)
            local age=row.since and duration(now-row.since) or "--:--:--"
            v.text(2,y,string.format("%3d  %-12s %-8s %s",row.id,row.name..(row.dirty and "*" or ""),row.state,age),t.text,bg)
        end
        if manager and v.ui then
            v.ui.button(v,t,1,v.h,8,"Focus","selected")
            v.ui.button(v,t,9,v.h,7,"Hide","focused")
            v.ui.button(v,t,16,v.h,9,"Close","focused")
            v.ui.button(v,t,25,v.h,8,"Sort","focused")
            v.ui.scrollbar(v,t,v.w,body,count,first-1,count,#rows)
        else
            v.text(2,v.h,manager and "Focus  Hide   Close    Sort" or "Q quit   S sort   Up/Down select",t.accent)
        end
    end
    app.sample()
    return app
end
