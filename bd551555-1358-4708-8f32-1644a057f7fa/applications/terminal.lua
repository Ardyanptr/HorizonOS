return function(d,w)
    local app = {cwd="/"}
    local rows, history, input, index, scroll = {}, {}, "", 1, 0
    app.history = history
    function app.output(msg,color)
        local width = w.w-4
        repeat
            rows[#rows+1] = {unicode.sub(msg,1,width),color}
            if #rows > 100 then table.remove(rows,1) end
            msg = unicode.sub(msg,width+1)
        until msg == ""
    end
    function app.trim()
        while #rows > 16 do table.remove(rows,1) end
        scroll = 0
    end
    function app.reset() rows = {} end
    function app.launch(name,arg) if name then d.open(name,arg) end end
    function app.confirm()
        app.output("Use Finder for removals in Desktop.")
        return 110
    end
    local monitor
    function app.monitor(mode)
        monitor=load_module("/system/monitor.lua")(mode,d,w)
        app.sample=monitor.sample
        w.title="Terminal / "..mode
    end
    function app.scroll(delta)
        if monitor then return monitor.scroll(delta) end
        scroll = math.max(0,math.min(#rows,scroll+delta*2))
    end
    function app.draw(v,t)
        if monitor then return monitor.draw(v,t) end
        -- Wrap only the visible history when the window gets narrower.
        local width=v.w-2
        local first=math.max(1,#rows-v.h+2-scroll)
        local last=math.min(#rows,first+v.h-2)
        local height=0
        for i=last,first,-1 do
            local entry=rows[i]
            local count=math.max(1,math.ceil(unicode.len(entry[1])/width))
            entry.base,entry.count=height,count
            height=height+count
            if height>=v.h-1 then first=i break end
        end
        height=math.min(height,v.h-1)
        for i=first,last do
            local entry=rows[i]
            for j=1,entry.count do
                local y=height-entry.base-entry.count+j
                if y>=1 then
                    local text=entry.count==1 and entry[1] or unicode.sub(entry[1],(j-1)*width+1,j*width)
                    v.text(2,y,text,not t.light and entry[2] or t.text)
                end
            end
        end
        v.ui.label(v,t,2,v.h,v.w-2,(app.cwd .. " $ " .. input .. "_"):sub(-(v.w-2)),"left",t.accent,t.side)
    end
    function app.key(char,code)
        if monitor then
            if monitor.key(char,code) then monitor,app.sample,w.title=nil,nil,nil end
            return
        end
        local promptOnly = scroll==0
        scroll = 0
        if code == 28 or code == 156 then
            if input == "exit" then d.close(w) return end
            app.output(app.cwd .. " $ " .. input)
            if input ~= "" then
                history[#history+1] = input
                if #history > 32 then table.remove(history,1) end
            end
            local command = input
            index,input = #history+1,""
            d.shell.execute(command,app)
            return
        elseif code == 200 or code == 208 then
            index = math.max(1,math.min(#history+1,index+(code == 200 and -1 or 1)))
            input = history[index] or ""
        elseif code == 14 then input = input:sub(1,-2)
        elseif char == 3 then input = ""
        elseif char >= 32 and char <= 126 and #input < 512 then input = input .. string.char(char) end
        if promptOnly then return {x=w.x+2,y=w.y+w.h-2,w=w.w-4,h=1} end
    end
    app.menus = {View={{"Clear",function() app.reset() d.invalidate(w) end}}}
    app.output("Horizon Shell   |   help   exit")
    return app
end
