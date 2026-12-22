return function(d,w)
    local app, options = {}, d.options
    local labels = {"Wallpaper","Appearance","Start in","Motion","Save preferences"}
    local selected, status = 1, "Enter to change"
    local function change(i)
        selected = i
        status = "Unsaved settings"
        if i == 1 then options.wall = options.wall % #d.names + 1
        elseif i == 2 then options.light = not options.light
        elseif i == 3 then options.startup = not options.startup
        elseif i == 4 then options.motion = not options.motion
        else
            local ok,err = d.prefs.save(d.fs,options)
            status = ok and "Saved" or (err or "Save failed")
        end
        if i <= 2 then d.apply() end
    end
    function app.draw(v,t)
        local values = {d.names[options.wall],options.light and "Light" or "Dark",
            options.startup and "Desktop" or "Shell",options.motion and "On" or "Off",""}
        for i,label in ipairs(labels) do
            local bg = i == selected and t.selected or t.panel
            v.fill(2,i,v.w-2,1,bg)
            v.text(3,i,label,t.text,bg)
            v.text(v.w-12,i,values[i],t.accent,bg)
        end
        v.text(3,v.h,status,t.muted)
    end
    function app.touch(x,y) if labels[y] then change(y) end end
    function app.key(char,code)
        if code == 28 then change(selected)
        elseif code == 200 then selected = (selected-2)%#labels+1
        elseif code == 208 then selected = selected%#labels+1 end
    end
    return app
end
