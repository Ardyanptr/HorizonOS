return function(d,w)
    local files = load_module("/desktop/files.lua")
    local userapp = load_module("/libraries/userapp.lua")
    local app, fs, dir = {}, d.fs, "/home/Apps"
    local names, selected, offset = {},1,0
    local status, running, loading = "Choose an app or add a URL",nil,false

    local function message(text)
        status = tostring(text):gsub("%c"," ")
        d.invalidate(w)
    end

    function app.refresh()
        names = {}
        if fs.isDirectory(dir) then
            for _, file in ipairs(assert(fs.list(dir))) do
                if file:match("^[%w_%-]+%.lua$") then names[#names+1] = file end
            end
        end
        table.sort(names)
        selected = math.max(1,math.min(selected,#names))
        d.invalidate(w)
    end

    local function finish()
        running = nil
        w.title = nil
        app.refresh()
        message("My applications")
    end

    local function run()
        local name = names[selected]
        if not name or running then return end
        local data = files.read(fs,files.join(dir,name))
        d.dialog("Run trusted code only. Open " .. name .. "?",nil,function()
            running = userapp.start(data,name)
            w.title = name
            d.invalidate(w)
        end,"Run")
    end

    local function review()
        if names[selected] then d.open("Editor",files.join(dir,names[selected])) end
    end

    local function install(url,name)
        if not name:match("^[%w_%-]+$") or #name>32 then
            return message("Use 1-32 letters, digits, - or _")
        end
        local file = name .. ".lua"
        local path = files.join(dir,file)
        if fs.exists(path) then return message("Name already in use") end
        loading = true
        message("Downloading " .. file)
        d.fetch(w,url,true,function(data,err,job)
            loading = false
            if not data then return message(err) end
            if job.mime and job.mime:find("html",1,true) then return message("Use a raw Lua URL") end
            local chunk, reason = userapp.compile(data,file)
            if not chunk then return message(reason) end
            if not fs.exists("/home") then assert(fs.makeDirectory("/home")) end
            if not fs.exists(dir) then assert(fs.makeDirectory(dir)) end
            local saved,failure = pcall(files.save,fs,path,data,false)
            if not saved then return message(failure) end
            app.refresh()
            for i, item in ipairs(names) do if item==file then selected=i end end
            message("Installed. Review source before Run.")
        end)
    end

    local function add()
        if running then return end
        if loading then
            d.cancel(w)
            loading = false
            return message("Cancelled")
        end
        d.dialog("Raw Lua URL (HTTPS)","",function(url)
            local name = url:match("/([%w_%-]+)%.lua$") or ""
            d.dialog("Save app as (without .lua)",name,function(value)
                install(url,value)
            end,"Install")
        end,"Next")
    end

    local function remove()
        local name = names[selected]
        if not name then return end
        d.dialog("Move "..name.." to Trash?",nil,function()
            if not fs.exists("/.Trash") then assert(fs.makeDirectory("/.Trash")) end
            files.transfer(fs,files.join(dir,name),files.join("/.Trash",name),true)
            app.refresh()
            message("Moved to Trash")
        end,"Remove")
    end

    local function invoke(method,...)
        if not running or not running[method] then return end
        local ok,err = pcall(running[method],...)
        if not ok then finish() message(err) end
    end

    function app.draw(v,t)
        if running then
            v.text(2,1,"< My apps",t.accent)
            local ok,err = pcall(userapp.draw,running,v,t)
            if not ok then
                running = nil
                w.title = nil
                message(err)
            end
            return
        end
        v.ui.button(v,t,2,1,8,loading and "Cancel" or "+ URL","selected")
        v.ui.button(v,t,11,1,4,"Run","focused")
        v.text(16,1,"Source",t.accent)
        v.text(24,1,"Remove",t.accent)
        v.text(2,2,dir,t.muted)
        local count = v.h-3
        offset = math.max(0,math.min(offset,selected-1))
        if selected>offset+count then offset=selected-count end
        if #names==0 then v.text(2,3,"Add a .lua application to start.",t.text) end
        for i=1,count do
            local name = names[offset+i]
            if not name then break end
            local bg = selected==offset+i and t.selected or t.panel
            v.fill(2,i+2,v.w-2,1,bg)
            v.text(3,i+2,name,t.text,bg,v.w-3)
        end
        v.text(2,v.h,status,t.muted,t.panel,v.w-2)
    end

    function app.touch(x,y,button)
        if running then
            if y==1 then finish() else invoke("touch",x,y-1,button) end
        elseif y==1 then
            if x<10 then add()
            elseif x<15 then run()
            elseif x<23 then review()
            elseif x<=30 then remove() end
        elseif y>=3 and y<w.h-2 and names[offset+y-2] then selected=offset+y-2 end
    end
    function app.scroll(delta)
        if not running then selected=math.max(1,math.min(#names,selected-delta)) end
    end
    function app.key(char,code)
        if running then
            if code==14 then finish() else invoke("key",char,code) end
        elseif code==28 then run()
        elseif code==200 then app.scroll(1)
        elseif code==208 then app.scroll(-1)
        elseif code==211 then remove()
        elseif char==43 then add() end
    end
    app.menus={File={{"Install via URL",add},{"Refresh apps",app.refresh}}}
    app.refresh()
    return app
end
