-- Shared controls for character-cell document windows.
return function(d,w,app)
    local ui={}
    ui.colors={0x2267AC,0x12735D,0xA54232,0x74469C,0x885809,0x243449}
    function ui.menu(items)
        local function page(start)
            local limit=math.max(3,d.g.h-4)
            local visible={}
            for n=start,math.min(#items,start+limit-1) do
                visible[#visible+1]=items[n]
            end
            if start>1 then table.insert(visible,1,{"< Previous",function() page(start-limit) end}) end
            if #items>=start+limit then
                visible[#visible+1]={"More >",function() page(start+limit) end}
            end
            d.menu(w.x+1,w.y+2,visible)
        end
        return function() page(1) end
    end
    function ui.palette(action)
        local list={}
        for i,name in ipairs({"Blue","Green","Coral","Violet","Amber","Slate","Default"}) do
            list[i]={name,function() action(i%7) end}
        end
        return ui.menu(list)
    end
    function ui.help(topics)
        local list={}
        for i,item in ipairs(topics) do
            list[i]={item[1],function() d.dialog(item[2]) end}
        end
        list[#list+1]={"Shortcuts",function() d.dialog("Ctrl+S save, Ctrl+Z undo, Ctrl+Y redo, Ctrl+K links, F1 help.") end}
        app.menus.Go=list
        return ui.menu(list)
    end
    local files=load_module("/desktop/files.lua")
    local path="/home/.office-"..w.name:lower()
    local prefs={theme=0,compact=false}
    if d.fs and d.fs.exists(path) then
        local ok,value=pcall(files.read,d.fs,path,128)
        if ok then
            local theme,compact=value:match("^Office1 ([0-3]) ([01])$")
            if theme then prefs.theme,prefs.compact=tonumber(theme),compact=="1" end
        end
    end
    local function set(theme,compact)
        local value="Office1 "..theme.." "..(compact and 1 or 0)
        if d.fs.exists(path) then
            assert(files.read(d.fs,path,128):match("^Office1 [0-3] [01]$"),"Settings path in use")
        end
        files.save(d.fs,path,value,true)
        prefs.theme,prefs.compact=theme,compact
        d.invalidate(w)
    end
    local settings={}
    for n,name in ipairs({"System theme","Light","Dark","High contrast"}) do
        settings[n]={name,function() set(n-1,prefs.compact) end}
    end
    settings[5]={"Toggle compact",function() set(prefs.theme,not prefs.compact) end}
    settings[6]={"Reset settings",function() set(0,false) end}
    ui.settings=ui.menu(settings)
    function ui.font(change)
        local list={}
        for i,label in ipairs({"Regular","Emphasis","All caps","Caps + emphasis"}) do
            list[i]={label,function() change(i-1) end}
        end
        return ui.menu(list)
    end
    local bright={0x87C8FF,0x78EAC2,0xFFAC97,0xDAB4FF,0xFFDB82,0xE3ECFA}
    function ui.ink(index,dark)
        if dark then return bright[index] end
        return ui.colors[index]
    end
    function ui.typeface(text,font,fg,bg)
        font=font or 0
        if font>=2 then text=text:upper() end
        if font%2==1 then fg,bg=bg,fg end
        return text,fg,bg
    end
    function ui.link(get,put)
        local function edit()
            d.dialog("Web address",get() or "https://",function(url)
                assert(url:match("^https?://[^%s%c]+$"),"Enter an http or https address")
                put(url)
            end,"Apply")
        end
        local function follow()
            local url=get()
            if not url then return edit() end
            assert(url:match("^https?://[^%s%c]+$"),"Invalid link")
            d.open("Browser",url)
        end
        ui.links=ui.menu({{"Open link",follow},{"Add or edit link",edit},{"Remove link",function() put(nil) end}})
        return ui.links,follow
    end
    local function extra() return prefs.compact and 0 or 1 end
    function ui.height() return w.h-2-extra() end
    local palette=load_module("/desktop/theme.lua")
    local light,dark=palette(true),palette(false)
    local contrast=palette(false)
    contrast.panel,contrast.side,contrast.text,contrast.muted=0,0x151515,0xFFFFFF,0xFFFF55
    contrast.selected,contrast.accent=0x004DA8,0x00FFFF
    function ui.ribbon(tabs,color,help)
        local current=2
        table.insert(tabs,1,{"File",{{"New",app.new},{"Save",app.save},{"Save as",app.saveAs},{"Settings",ui.settings}}})
        tabs[#tabs+1]={"View",{{"Settings",ui.settings},{"Zoom",function() d.zoom(w) end},{"Help",help}}}
        local draw,touch,key=app.draw,app.touch,app.key
        function app.key(c,k)
            if not (ui.presenting and ui.presenting()) then
                if k==59 then return help() end
                if c==11 and ui.links then return ui.links() end
            end
            return key(c,k)
        end
        local targets={}
        local function row(v,y,items,fg,bg,selected)
            local x=1
            targets[y]={}
            v.fill(1,y,v.w,1,bg)
            for i,item in ipairs(items) do
                local label=" "..item[1].." "
                local active=selected==i
                local action=item[2]
                if selected then
                    action=function()
                        current=i
                        if prefs.compact then ui.menu(item[2])() end
                    end
                end
                v.text(x,y,label,active and bg or fg,active and fg or bg)
                for j=x,x+#label-1 do targets[y][j]=action end
                x=x+#label
            end
        end
        function app.draw(v,t)
            t=({light,dark,contrast})[prefs.theme] or t
            local offset=extra()
            v.fill(1,1,v.w,v.h,t.panel)
            if ui.presenting and ui.presenting() then return draw(v,t) end
            row(v,1,tabs,0xFFFFFF,prefs.theme==3 and 0 or color,current)
            if offset==1 then row(v,2,tabs[current][2],t.text,t.side) end
            local view={w=v.w,h=v.h-offset,ui=v.ui}
            function view.text(x,y,...) v.text(x,y+offset,...) end
            function view.fill(x,y,...) v.fill(x,y+offset,...) end
            draw(view,t)
        end
        function app.touch(x,y)
            if ui.presenting and ui.presenting() then return touch(x,y) end
            if y<=1+extra() then
                local action=targets[y] and targets[y][x]
                if action then action() end
            else touch(x,y-extra()) end
        end
        table.insert(app.menus.File,{"Settings",ui.settings})
    end
    function ui.copy(data)
        local out={}
        for k,v in pairs(data) do out[k]=v end
        return out
    end
    -- Return the next visual line without losing spaces at a wrap.
    function ui.line(text,width)
        if #text<=width then return text,"" end
        local n=text:sub(1,width):match(".*() ") or width
        return text:sub(1,n),text:sub(n+1)
    end
    return ui
end
