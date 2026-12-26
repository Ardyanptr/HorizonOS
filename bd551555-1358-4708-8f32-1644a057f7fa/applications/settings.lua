return function(d,w)
    local app, options = {},d.options
    local hardware = load_module("/drivers/drivers.lua").load("hardware")
    local tab, selected, status = 1,1,"Tab switches pages"
    local labels = {
        {"Wallpaper","Appearance","Start in","Animations","Low power"},
        {"Display","Free RAM","Internet Card","Internet access","Renderer"},
        {"Passcode","Remove passcode","Lock now"}
    }
    local function toggle(value) return value and "On" or "Off" end
    local card, ram
    function app.refresh()
        local internet = hardware.get("internet")
        card = not internet and "Missing" or
            (internet.isHttpEnabled and not internet.isHttpEnabled() and "HTTP off" or "Present")
        ram = math.floor(computer.freeMemory()/1024) .. " KiB"
    end

    local function page(index)
        tab,selected = index,index==2 and 4 or 1
        if index==3 then status="Changes save immediately" else status="Tab switches pages" end
        if tab==2 then app.refresh() end
    end

    local function change(i)
        selected = i
        if tab==3 then
            if i==1 then status=d.passcode(false)
            elseif i==2 and d.hasPasscode() then status=d.passcode(true)
            elseif i==3 then d.lock() end
            return
        end
        if i==6 then
            local ok,reason = d.prefs.save(d.fs,options)
            status = ok and "Saved" or (reason or "Save failed")
            return
        end
        if tab==2 and i<=3 then
            app.refresh()
            status = "Hardware refreshed"
            return
        end
        status = "Unsaved changes"
        if tab==2 then
            if i==4 then d.setNetwork(not options.network)
            else
                options.software = not options.software
                status = "Save and reopen desktop"
            end
        elseif i==1 then
            options.wall = options.wall % #d.names + 1
            if options.lowPower then status="Wallpaper paused in Eco" end
            d.apply()
        elseif i==2 then options.light = not options.light d.apply()
        elseif i==3 then options.startup = not options.startup
        elseif i==4 then
            options.motion = not options.motion
            if options.lowPower then status="Motion paused in Eco" end
        elseif i==5 then options.lowPower = not options.lowPower d.apply() end
    end

    function app.draw(v,t)
        for i,name in ipairs({"General","Hardware","Security"}) do
            v.ui.tab(v,t,1+(i-1)*12,1,12,name,tab==i)
        end
        local values
        if tab==1 then
            values={d.names[options.wall],options.light and "Light" or "Dark",
                options.startup and "Desktop" or "Shell",toggle(options.motion),toggle(options.lowPower)}
        elseif tab==3 then
            local enabled=d.hasPasscode()
            values={enabled and "Change" or "Set up",enabled and "Remove" or "Off","F12"}
        else
            values={d.g.w.."x"..d.g.h.." "..d.g.renderer(),ram,card,
                toggle(options.network),options.software and "Software" or "Auto"}
        end
        local nextRow=v.ui.container(t.padding,3,v.w-t.padding,0)
        for i,label in ipairs(labels[tab]) do
            local bg = i==selected and t.selected or t.panel
            local r=nextRow()
            if i==selected then v.fill(r.x,r.y,r.w,1,bg) end
            v.text(3,r.y,label,t.text,bg)
            if tab==1 and i==1 then
                v.ui.dropdown(v,t,v.w-14,r.y,13,values[i],bg)
            elseif tab==1 and i==4 then
                v.ui.checkbox(v,t,v.w-5,r.y,options.motion,bg)
            elseif (tab==1 and i==5) or (tab==2 and i==4) then
                v.ui.switch(v,t,v.w-7,r.y,values[i]=="On",bg)
            else
                v.ui.label(v,t,v.w-17,r.y,16,values[i],"right",t.accent,bg)
            end
        end
        if tab==3 then
            v.text(2,7,"Protects startup and manual lock.",t.muted)
            v.text(2,v.h,status,t.accent)
            return
        end
        v.text(2,v.h,status,t.muted,t.panel,v.w-11)
        v.ui.button(v,t,v.w-8,v.h,8,"Save",selected==6 and "selected" or "focused")
    end
    function app.touch(x,y)
        if y==1 then page(x<13 and 1 or x<25 and 2 or 3)
        elseif tab==1 and y==3 and x>=w.w-16 then
            local list={}
            for i,name in ipairs(d.names) do
                list[i]={name,function() options.wall=i status="Unsaved changes" d.apply() end}
            end
            d.menu(w.x+x,w.y+y,list)
        elseif tab~=3 and y==w.h-2 and x>=w.w-10 then change(6)
        elseif y>=3 and y<=#labels[tab]+2 then change(y-2) end
    end
    function app.key(char,code)
        local count=tab==3 and 3 or 6
        if code==15 or code==205 then page(tab%3+1)
        elseif code==203 then page((tab+1)%3+1)
        elseif char==19 and tab~=3 then change(6)
        elseif code==28 then change(selected)
        elseif code==200 then selected=(selected-2)%count+1
        elseif code==208 then selected=selected%count+1 end
    end
    page(1)
    return app
end
