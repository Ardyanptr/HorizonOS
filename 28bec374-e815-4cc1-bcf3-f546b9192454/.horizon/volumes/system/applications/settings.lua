return function(d,w)
    local app, options = {},d.options
    local hardware = load_module("/drivers/drivers.lua").load("hardware")
    local tab, selected, status = 1,1,"Tab switches pages"
    local labels = {
        {"Wallpaper","Appearance","Start in","Animations","Low power"},
        {"Display","Free RAM","Internet Card","Internet access","Renderer"}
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
        tab,selected = index,index==1 and 1 or 4
        if tab==2 then app.refresh() end
    end

    local function change(i)
        selected = i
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
        v.text(3,1,"General",tab==1 and t.accent or t.muted)
        v.text(15,1,"Hardware",tab==2 and t.accent or t.muted)
        local values
        if tab==1 then
            values={d.names[options.wall],options.light and "Light" or "Dark",
                options.startup and "Desktop" or "Shell",toggle(options.motion),toggle(options.lowPower)}
        else
            values={d.g.w.."x"..d.g.h.." "..d.g.renderer(),ram,card,
                toggle(options.network),options.software and "Software" or "Auto"}
        end
        for i,label in ipairs(labels[tab]) do
            local bg = i==selected and t.selected or t.panel
            v.fill(2,i+2,v.w-2,1,bg)
            v.text(3,i+2,label,t.text,bg)
            v.text(v.w-#values[i]-2,i+2,values[i],t.accent,bg)
        end
        v.text(2,v.h,status,t.muted,t.panel,v.w-11)
        v.text(v.w-8,v.h,"[Save]",t.accent,selected==6 and t.selected or t.panel)
    end
    function app.touch(x,y)
        if y==1 then page(x<13 and 1 or 2)
        elseif y==w.h-2 and x>=w.w-10 then change(6)
        elseif y>=3 and y<=7 then change(y-2) end
    end
    function app.key(char,code)
        if code==15 or code==203 or code==205 then page(3-tab)
        elseif char==19 then change(6)
        elseif code==28 then change(selected)
        elseif code==200 then selected=(selected-2)%6+1
        elseif code==208 then selected=selected%6+1 end
    end
    page(1)
    return app
end
