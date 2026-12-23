local desktop = {}

local function run(display, shell, first, requests, arg, log)
    local drivers = load_module("/drivers/drivers.lua")
    local memory = drivers.load("memory")
    local prefs = load_module("/desktop/preferences.lua")
    local fs = shell.fs or component.proxy(computer.getBootAddress())
    local options = prefs.read(fs)
    local gui = load_module("/libraries/gui.lua")
    local palette = load_module("/desktop/theme.lua")
    local wallpaper = load_module("/desktop/wallpaper.lua")
    local compositor = load_module("/desktop/compositor.lua")
    local d = {
        shell=shell, windows={}, apps={}, time=drivers.load("timer").uptime,
        fs=fs, prefs=prefs, names=wallpaper.names,
        window=load_module("/desktop/window.lua"), taskbar=load_module("/desktop/taskbar.lua"),
        bar=load_module("/desktop/menubar.lua")
    }
    if log then
        log.info("desktop: "..(options.light and "light" or "dark").." theme")
        log.info("desktop: power saving "..(options.lowPower and "on" or "off"))
        log.info("desktop: network preference "..(options.network and "on" or "off"))
        log.info("video: "..(options.software and "software requested" or "trying GPU buffer"))
        log.detach()
    end
    local g=gui(display,memory,options.software)
    d.g=g
    if log then log.ok("video: "..g.renderer().." renderer initialized") end
    d.options = options
    local running, drag, damage, motion = true

    -- Cache app factories only. Closing a window always releases its state.
    local factories = {}
    local pressure = false
    local function balance()
        if memory.available() < 16384 and (not pressure or next(factories)) then
            pressure = true
            factories = {}
            g.trim()
            motion = nil
            for _, w in ipairs(d.windows) do
                if w.app.trim then w.app.trim() end
            end
            memory.reclaim()
        elseif memory.available() > 65536 then
            pressure = false
        end
    end

    function d.cancel(w)
        if requests[w] then requests[w].close() requests[w] = nil end
    end

    function d.fetch(w, url, secure, done)
        d.cancel(w)
        if not options.network then return done(nil,"Internet disabled in Settings") end
        local internet = drivers.load("internet")
        local ok, job, reason = pcall(internet.request,url,secure)
        if not ok or not job then
            done(nil,tostring(reason or job))
        else
            job.done = done
            requests[w] = job
        end
        d.invalidate(w)
    end

    function d.setNetwork(enabled)
        options.network = enabled
        if not enabled then
            for win,job in pairs(requests) do
                d.cancel(win)
                job.done(nil,"Internet disabled in Settings")
                d.invalidate(win)
            end
        end
    end

    local function poll()
        for win, job in pairs(requests) do
            local finished,data,err = job.poll()
            if finished then
                requests[win] = nil
                local ok, reason = pcall(job.done,data,err,job)
                if not ok then d.dialog(tostring(reason)) end
                if not win.hidden then d.invalidate(win) end
            end
        end
    end

    function d.invalidate(box)
        local x, y = box and box.x or 1, box and box.y or 1
        local right, bottom = x + (box and box.w or g.w), y + (box and box.h or g.h)
        if damage then
            right, bottom = math.max(right, damage.x+damage.w), math.max(bottom, damage.y+damage.h)
            x, y = math.min(x, damage.x), math.min(y, damage.y)
        end
        damage = {x=x,y=y,w=right-x,h=bottom-y}
    end

    function d.apply()
        d.theme = palette(d.options.light)
        if options.lowPower then
            motion = nil
            d.wall = function() g.fill(1,2,g.w,g.h-2,d.theme.side) end
        else
            d.wall = wallpaper.build(g, options.wall)
        end
        d.chrome = true
        d.invalidate()
    end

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

    local function focus(w)
        local old = d.active()
        if old == w then return end
        if old then d.invalidate(old) end
        detach(w)
        w.hidden = false
        table.insert(d.windows, w)
        d.invalidate(w)
        d.chrome = true
    end

    local function dismiss()
        if d.popup then
            d.invalidate(d.popup)
            -- A menu may cover a transparent window corner.
            d.chrome = true
        end
        d.popup = nil
    end

    function d.menu(x, y, items)
        local w, h = 22, #items + 2
        local pad = h <= g.h-1 and 1 or 0
        h = #items + 2*pad
        x, y = math.max(1, math.min(x, g.w-w+1)), math.max(2, math.min(y, g.h-h+1))
        local p = {x=x,y=y,w=w,h=h,index=1,pad=pad}
        function p.draw()
            local t = d.theme
            g.fill(x, y, w, h, t.side)
            for i, item in ipairs(items) do
                local bg = i == p.index and t.selected or t.side
                g.fill(x+1, y+i-1+pad, w-2, 1, bg)
                g.text(x+2, y+i-1+pad, item[1], t.text, bg, w-3)
            end
        end
        function p.input(event, a, b)
            if event == "key_down" then
                if b == 200 then p.index = (p.index-2)%#items+1 return end
                if b == 208 then p.index = p.index%#items+1 return end
                if b == 1 then dismiss() return end
                if b ~= 28 then return end
            elseif event == "touch" then
                if not g.inside(p,a,b) or not items[b-y+1-pad] then dismiss() return end
                p.index = b-y+1-pad
            else return end
            dismiss()
            items[p.index][2]()
        end
        d.popup = p
        d.invalidate(p)
    end

    function d.dialog(title, value, action, label)
        local w, h = math.min(52, g.w-2), 7
        local x, y = math.floor((g.w-w)/2)+1, math.floor((g.h-h)/2)+1
        local p = {x=x,y=y,w=w,h=h}
        function p.draw()
            local t = d.theme
            g.fill(x,y,w,h,t.side)
            g.text(x+2,y+1,title,t.text,t.side,w-4)
            if value then
                g.fill(x+2,y+3,w-4,1,t.selected)
                g.text(x+2,y+3,(value.."_"):sub(-(w-4)),t.text,t.selected)
            elseif #title > w-4 then
                g.text(x+2,y+2,title:sub(w-3),t.muted,t.side,w-4)
            end
            if action then g.text(x+2,y+5,"Cancel",t.muted,t.side) end
            g.text(x+w-11,y+5,label or "OK",t.accent,t.side,10)
        end
        function p.input(event, a, b)
            if event == "clipboard" and value then
                value = (value .. a:gsub("[^ -~]","")):sub(1,1024)
                return
            end
            if event == "key_down" then
                if b == 1 then dismiss() return end
                if b ~= 28 then
                    if value then
                        if b == 211 then value = ""
                        elseif b == 14 then value = value:sub(1,-2)
                        elseif a >= 32 and a <= 126 and #value < 1024 then value = value .. string.char(a) end
                    end
                    return
                end
            elseif event == "touch" then
                if b ~= y+5 or not g.inside(p,a,b) then return end
                if a < x+w-11 then
                    if a <= x+8 then dismiss() end
                    return
                end
            else return end
            dismiss()
            if action then action(value) end
        end
        d.popup = p
        d.invalidate(p)
    end

    local function guard(w, action)
        if w and w.app.dirty then
            d.dialog("Discard unsaved changes?",nil,action,"Discard")
        else action() end
    end

    local function guardAll(action)
        for _,win in ipairs(d.windows) do
            if win.app.dirty then
                return d.dialog("Discard all unsaved changes?",nil,action,"Discard")
            end
        end
        action()
    end

    function d.logout()
        guardAll(function() running = false end)
    end

    function d.power(reboot)
        guardAll(function()
            d.dialog(reboot and "Restart HorizonOS?" or "Shut down HorizonOS?", nil,
                function() computer.shutdown(reboot) end, reboot and "Restart" or "Shut down")
        end)
    end

    local function hide(w, close)
        d.invalidate(w)
        if close then d.cancel(w) detach(w) d.apps[w.name] = nil else w.hidden = true end
        if d.active() then d.invalidate(d.active()) end
        d.chrome = true
    end
    function d.close(w) guard(w, function() hide(w,true) end) end
    function d.minimize(w) hide(w,false) end
    function d.zoom(w)
        d.chrome = true
        d.invalidate(w)
        d.window.bounds(d,w)
        d.invalidate(w)
    end

    local serial=0
    function d.open(name, arg)
        local w = d.apps[name]
        if w then
            focus(w)
            if arg and w.app.open then
                guard(w,function() w.app.open(arg) d.invalidate(w) end)
            elseif w.app.refresh then w.app.refresh() end
            d.invalidate(w)
            return
        end
        local module = name == "Trash" and "finder" or name:lower()
        local create = factories[module] or load_module("/applications/" .. module .. ".lua")
        if not pressure then factories[module] = create end
        local width = math.min(g.w, name == "About" and 42 or math.max(38, math.floor(g.w*0.72)))
        local height = math.min(g.h-2, name == "About" and 10 or math.max(11,math.floor(g.h*0.68)))
        local offset = #d.windows%4
        local x = math.min(g.w-width+1,math.floor((g.w-width)/2)+1+offset*2)
        local y = math.min(g.h-height,math.floor((g.h-height-2)/2)+2+offset)
        serial=serial+1
        w = {x=x,y=y,w=width,h=height,name=name,id=serial,started=d.time()}
        w.app = create(d,w,arg)
        d.apps[name] = w
        focus(w)
        if w.app.sample then w.app.sample() end
        if not pressure and not options.lowPower and d.options.motion and g.h >= 20 then
            motion = {w=w,y=y,start=d.time()}
            w.y = math.min(y+3,g.h-height)
            d.invalidate(w)
        end
    end

    local security
    local function securityModule()
        if not security then security=load_module("/desktop/lock.lua") end
        return security
    end
    function d.hasPasscode() return securityModule().enabled(fs) end
    function d.passcode(remove)
        d.invalidate()
        d.chrome=true
        return securityModule().configure(fs,g,remove)
    end
    function d.lock()
        if not d.hasPasscode() then
            return d.dialog("Set a passcode in Settings > Security first.")
        end
        dismiss()
        drag,d.dragPath,motion=nil,nil,nil
        shell.locked=true
        security.unlock(fs,g,false)
        shell.locked=false
        d.chrome=true
        d.invalidate()
    end

    local function dispatch(event,a,b,c)
        if event=="key_down" and b==88 then return d.lock() end
        if d.popup then
            if event == "touch" or event == "key_down" or event == "clipboard" then
                d.invalidate(d.popup)
                d.popup.input(event,a,b)
            end
            return
        end
        if d.widgets.input(event,a,b) then return end
        local w = d.active()
        if event == "clipboard" and w and w.app.paste then
            w.app.paste(a)
            d.invalidate(w)
            return
        end
        if event == "drop" then
            local path=d.dragPath
            d.dragPath=nil
            if path and not drag then
                for i=#d.windows,1,-1 do
                    local dest=d.windows[i]
                    if not dest.hidden and g.inside(dest,a,b) then
                        if dest.app.receive then
                            focus(dest)
                            dest.app.receive(path,a-dest.x,b-dest.y)
                            d.invalidate(dest)
                        end
                        break
                    end
                end
            end
            if not path and not drag and w and w.app.drop then
                w.app.drop(a-w.x,b-w.y,c)
                d.invalidate(w)
            end
            drag = nil
            return
        end
        -- Bring the receiver forward as soon as a file crosses its visible edge.
        if event == "drag" and d.dragPath and not drag then
            for i=#d.windows,1,-1 do
                local dest=d.windows[i]
                if not dest.hidden and g.inside(dest,a,b) then
                    if dest.app.receive then focus(dest) end
                    break
                end
            end
            return
        end
        if event == "drag" and not drag and w and w.app.drag and g.inside(w,a,b) then
            w.app.drag(a-w.x,b-w.y,c)
            d.invalidate(w)
            return
        end
        if event == "drag" and drag and w == drag.w then
            local x = math.max(1,math.min(g.w-w.w+1,a-drag.x))
            local y = math.max(2,math.min(g.h-w.h,b-drag.y))
            if x == w.x and y == w.y then return end
            d.invalidate(w)
            w.x, w.y = x, y
            d.invalidate(w)
            return
        end
        if event == "key_down" then
            if b == 1 then d.bar.open(d,d.menus[1]) return end
            if w and w.app.key then w.app.key(a,b) d.invalidate(w) end
            return
        end
        if event == "scroll" then
            if w and w.app.scroll and g.inside(w,a,b) then w.app.scroll(c) d.invalidate(w) end
            return
        end
        if event ~= "touch" then return end
        d.dragPath=nil
        drag = nil
        for _, item in ipairs(d.menus) do
            if g.inside(item,a,b) then d.bar.open(d,item) return end
        end
        for _, item in ipairs(d.targets) do
            if g.inside(item,a,b) then d.taskbar.click(d,item) return end
        end
        for i = #d.windows,1,-1 do
            local win = d.windows[i]
            if not win.hidden and g.inside(win,a,b) then
                focus(win)
                local x,y = a-win.x,b-win.y
                if y == 0 then
                    if x == 2 then d.close(win)
                    elseif x == 4 then d.minimize(win)
                    elseif x == 6 then d.zoom(win)
                    elseif not win.normal then drag = {w=win,x=x,y=y} end
                elseif win.app.touch then
                    win.app.touch(x,y,c)
                    d.invalidate(win)
                end
                return
            end
        end
        if c==1 then d.menu(a,b,{{"Add widgets",d.widgets.menu},{"Task Manager",function() d.open("Tasks") end},{"Wallpaper",function() d.open("Settings") end}})
        else d.widgets.touch(a,b) end
    end

    d.widgets=load_module("/desktop/widgets.lua")(d)
    local nextSample=0
    d.apply()
    if log then log.ok("desktop: theme and background applied") end
    if first then d.open(first,arg) end
    local refresh, nextDrag = d.time()+5, 0
    while running do
        balance()
        if next(requests) then poll() end
        if motion then
            local w = motion.w
            local t = math.min(1,(d.time()-motion.start)/0.16)
            d.invalidate(w)
            w.y = math.min(g.h-w.h,motion.y+math.floor(3*(1-t)^3+0.5))
            d.invalidate(w)
            if t >= 1 then motion = nil end
        end
        local active=d.active()
        local animate=active and not d.popup and active.app.playing and active.app.tick
        local now=d.time()
        local sampling=d.widgets.active()
        for _,win in ipairs(d.windows) do
            if not win.hidden and win.app.sample then
                sampling=true
                if now>=nextSample then win.app.sample() d.invalidate(win) end
            end
        end
        if sampling and now>=nextSample then
            d.widgets.sample()
            nextSample=now+(options.lowPower and 3 or 1)
        end
        if animate and now >= (active.nextFrame or 0) then
            local ok,err=pcall(animate,math.min(0.15,now-(active.lastFrame or now)))
            active.lastFrame=now
            active.nextFrame=now+(options.lowPower and 0.1 or 0.05)
            if not ok then active.app.playing=false d.dialog(tostring(err)) end
            d.invalidate(active)
        end
        -- Collapse bursts of mouse motion into one repaint. Drop always flushes.
        if damage and (not drag or d.time() >= nextDrag) then
            if drag then nextDrag = d.time()+(options.lowPower and 0.12 or 0.04) end
            local region = damage
            damage = nil
            compositor.paint(d,region)
            if log then
                log.ok("compositor: first frame painted via "..g.renderer())
                log.finish("desktop")
                log=nil
            end
        end
        if d.chrome or d.time() >= refresh then
            compositor.paint(d,{x=1,y=1,w=g.w,h=1})
            if d.chrome then compositor.paint(d,{x=1,y=g.h,w=g.w,h=1}) end
            d.chrome, refresh = false, d.time()+(options.lowPower and 30 or 5)
        end
        local timeout = motion and 0.04 or math.max(0,refresh-d.time())
        if sampling then timeout=math.min(timeout,math.max(0,nextSample-d.time())) end
        if animate then timeout=math.min(timeout,math.max(0,active.nextFrame-d.time())) end
        if next(requests) then timeout = math.min(timeout,options.lowPower and 0.15 or 0.05) end
        if drag and damage then timeout = math.min(timeout,math.max(0,nextDrag-d.time())) end
        local event, _, a,b,c = computer.pullSignal(timeout)
        if event then
            if motion and (event == "touch" or event == "key_down") then motion = nil end
            local ok, err = pcall(dispatch,event,a,b,c)
            if shell.locked then error("Lock screen unavailable",0) end
            if not ok then d.dialog(tostring(err)) end
        end
    end
end
function desktop.run(display,shell,first,arg,log)
    local requests = {}
    local ok, err, warning = pcall(run,display,shell,first,requests,arg,log)
    for _, job in pairs(requests) do job.close() end
    display.releaseBuffer()
    if not ok then error(err,0) end
    return warning
end
return desktop

