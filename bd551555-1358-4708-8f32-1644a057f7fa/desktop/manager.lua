-- The stack is ordered back to front. byId is authoritative for individual windows.
return function(d,loadFactory)
    local g,processes=d.g,d.processes
    local wm={byId={},multiple={Terminal=true,Editor=true,Finder=true}}
    local lastTitle,lastTime,alt,cycle
    function d.active()
        for i = #d.windows, 1, -1 do
            if not d.windows[i].hidden then return d.windows[i] end
        end
    end

    local function detach(w)
        for i, other in ipairs(d.windows) do
            if other == w then table.remove(d.windows, i) break end
        end
    end

    function d.focus(w)
        if w.closed then return end
        local old = d.active()
        if old == w then d.apps[w.name]=w return end
        wm.drag=nil
        if old then d.invalidate(old) end
        detach(w)
        w.hidden = false
        table.insert(d.windows, w)
        d.apps[w.name]=w
        d.invalidate(w)
        d.chrome = true
    end

    local function guard(w, action)
        if w and w.app.dirty then
            d.dialog("Discard unsaved changes?",nil,action,"Discard")
        else action() end
    end

    local function hide(w, close)
        d.invalidate(w)
        if lastTitle==w then lastTitle=nil end
        if wm.drag and wm.drag.w==w then wm.drag=nil end
        cycle=nil
        if close then
            if wm.motion and wm.motion.w==w then wm.motion=nil end
            processes.stop(w.id)
            detach(w)
            wm.byId[w.id]=nil
            w.closed=true
            d.apps[w.name]=nil
            for i=#d.windows,1,-1 do
                if d.windows[i].name==w.name then d.apps[w.name]=d.windows[i] break end
            end
        else w.hidden = true end
        local active=d.active()
        if active then d.apps[active.name]=active d.invalidate(active) end
        d.chrome = true
    end
    function d.close(w) guard(w, function() hide(w,true) end) end
    function d.minimize(w) hide(w,false) end
    function d.zoom(w)
        d.chrome = true
        d.invalidate(w)
        if w.normal then
            w.x,w.y,w.w,w.h=table.unpack(w.normal)
            w.normal=nil
        else
            w.normal={w.x,w.y,w.w,w.h}
            w.x,w.y,w.w,w.h=1,2,g.w,g.h-2
        end
        if w.app.resize then w.app.resize() end
        d.invalidate(w)
    end

    function d.open(name, arg, fresh)
        local w = d.apps[name]
        if fresh and wm.multiple[name] then w=nil end
        if w then
            d.focus(w)
            if arg and w.app.open then
                guard(w,function() w.app.open(arg) d.invalidate(w) end)
            elseif w.app.refresh then w.app.refresh() end
            d.invalidate(w)
            return w
        end
        local create,animate=loadFactory(name)
        if not create then return end
        local width = math.min(g.w, name == "About" and 42 or math.max(38, math.floor(g.w*0.72)))
        local height = math.min(g.h-2, name == "About" and 10 or math.max(11,math.floor(g.h*0.68)))
        local offset = #d.windows%4
        local x = math.min(g.w-width+1,math.floor((g.w-width)/2)+1+offset*2)
        local y = math.min(g.h-height,math.floor((g.h-height-2)/2)+2+offset)
        w = {x=x,y=y,w=width,h=height,name=name}
        local process = processes.start(name,function() d.cancel(w) end)
        w.id, w.started = process.id, process.started
        local created, app = pcall(create,d,w,arg)
        if not created or type(app)~="table" then
            processes.stop(w.id)
            return d.dialog(tostring(app))
        end
        w.app = app
        wm.byId[w.id]=w
        d.focus(w)
        if animate and not d.options.lowPower and d.options.motion and g.h >= 20 then
            wm.motion = {w=w,y=y,start=d.time()}
            w.y = math.min(y+3,g.h-height)
            d.invalidate(w)
        end
        return w
    end
    function wm.shortcut(event,code)
        if event~="key_down" and event~="key_up" then return false end
        if code==56 or code==184 then
            alt=event=="key_down"
            if not alt then cycle=nil end
            return true
        end
        if event~="key_down" or not alt or code~=15 then return false end
        if not cycle then
            cycle={index=1}
            local current=d.active()
            if current then cycle[1]=current else cycle.index=0 end
            for i=#d.windows,1,-1 do
                if d.windows[i]~=current then cycle[#cycle+1]=d.windows[i] end
            end
        end
        if #cycle>0 then
            cycle.index=cycle.index%#cycle+1
            d.focus(cycle[cycle.index])
        end
        return true
    end

    local function minimum(w)
        return math.min(g.w,38),math.min(g.h-2,w.name=="About" and 10 or 11)
    end

    function wm.touch(a,b,button)
        for i=#d.windows,1,-1 do
            local w=d.windows[i]
            if not w.hidden and g.inside(w,a,b) then
                d.focus(w)
                local x,y=a-w.x,b-w.y
                if y==0 then
                    if x==2 then d.close(w)
                    elseif x==4 then d.minimize(w)
                    elseif x==6 then d.zoom(w)
                    elseif lastTitle==w and d.time()-lastTime<0.45 then
                        lastTitle=nil
                        d.zoom(w)
                    else
                        lastTitle,lastTime=w,d.time()
                        wm.drag={w=w,x=x,y=y}
                    end
                elseif not w.normal and x>=w.w-2 and y==w.h-1 then
                    wm.drag={w=w,resize=true}
                elseif w.app.touch then
                    w.app.touch(x,y,button)
                    d.invalidate(w)
                end
                return true
            end
        end
    end

    function wm.pointer(event,a,b)
        local drag=wm.drag
        if not drag or (event~="drag" and event~="drop") then return false end
        local w=drag.w
        if event=="drop" then wm.drag=nil end
        if event=="drop" and not drag.resize and a==w.x+drag.x and b==w.y
            and (not drag.moved or (a>1 and a<g.w)) then return true end
        lastTitle=nil
        drag.moved=true
        local minW,minH=minimum(w)
        d.invalidate(w)
        if drag.resize then
            w.w=math.min(g.w-w.x+1,math.max(minW,a-w.x+1))
            w.h=math.min(g.h-w.y,math.max(minH,b-w.y+1))
        else
            if w.normal then
                d.zoom(w)
                drag.x=math.min(drag.x,w.w-1)
            end
            w.x=math.max(1,math.min(g.w-w.w+1,a-drag.x))
            w.y=math.max(2,math.min(g.h-w.h,b))
            if event=="drop" then
                if b<=1 then d.zoom(w)
                elseif a<=1 or a>=g.w then
                    w.normal={w.x,w.y,w.w,w.h}
                    w.w=math.max(minW,math.floor(g.w/2))
                    w.x,w.y,w.h=a<=1 and 1 or g.w-w.w+1,2,g.h-2
                end
            end
        end
        if w.app.resize and drag.resize then w.app.resize() end
        d.invalidate(w)
        return true
    end
    return wm
end
