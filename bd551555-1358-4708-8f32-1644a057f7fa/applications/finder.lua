return function(d, w, start)
    local files = load_module("/desktop/files.lua")
    local fs, app = d.fs, {}
    local trash = "/.Trash"
    local dir = w.name == "Trash" and trash or start or "/"
    local items, back, forward = {}, {}, {}
    local selected, offset, icons = 1, 0, false
    local stride=1
    local sidebar, columns, visible, free, lastClick, lastItem
    local places = {{"Horizon HD","/"},{"Home","/home"},{"Desktop","/home/Desktop"},
        {"Documents","/home/Documents"},{"Apps","/applications"},{"System","/system"},{"Trash",trash}}

    function app.refresh()
        local list, err = fs.list(dir)
        if not list and dir ~= trash then error(err or "Cannot list folder",0) end
        items = {}
        for _, name in ipairs(list or {}) do
            local folder = name:sub(-1) == "/"
            name = name:gsub("/$","")
            if name:sub(1,1) ~= "." and name ~= "" then
                items[#items+1] = {name=name, folder=folder}
            end
        end
        table.sort(items,function(a,b)
            if a.folder ~= b.folder then return a.folder end
            return a.name:lower() < b.name:lower()
        end)
        free = math.floor((fs.spaceTotal()-fs.spaceUsed())/1024)
        selected = math.max(1,math.min(#items,selected))
        offset = math.min(offset,math.max(0,#items-1))
        lastItem = nil
        d.invalidate(w)
    end

    local function navigate(path, history)
        if path ~= trash and not fs.isDirectory(path) then
            d.dialog("Create " .. path .. "?",nil,function()
                files.writable(path)
                assert(fs.makeDirectory(path))
                navigate(path)
            end,"Create")
            return
        end
        if not history and dir ~= path then back[#back+1] = dir forward = {} end
        dir, selected, offset = path, 1, 0
        app.refresh()
    end
    app.open = navigate

    local function previous()
        if #back > 0 then forward[#forward+1] = dir navigate(table.remove(back),true) end
    end
    local function following()
        if #forward > 0 then back[#back+1] = dir navigate(table.remove(forward),true) end
    end
    local function up() navigate(files.parent(dir)) end
    local function current()
        if not items[selected] then error("Select an item",0) end
        return files.join(dir,items[selected].name)
    end
    local function isLua()
        local item = items[selected]
        return item and not item.folder and item.name:lower():match("%.lua$")
    end
    local function edit()
        local path = current()
        if items[selected].folder then return d.dialog("Select a file to edit") end
        d.open("Editor",path)
    end
    local function runLua()
        if not isLua() then return d.dialog("Select a Lua file") end
        local file = {name=items[selected].name,data=files.read(fs,current())}
        d.dialog("Run trusted code only. Open " .. file.name .. "?",nil,function()
            d.open("Lua",file)
        end,"Run")
    end
    local function open()
        local path = current()
        if items[selected].folder then navigate(path)
        elseif isLua() then runLua()
        elseif path:lower():match("%.words$") then d.open("Words",path)
        elseif path:lower():match("%.slides$") then d.open("Slides",path)
        elseif path:lower():match("%.sheet$") or path:lower():match("%.csv$") then d.open("Sheets",path)
        elseif path:lower():match("%.ppm$") then d.open("Paint",path)
        elseif path:lower():match("%.cut$") then d.open("Cut",path)
        elseif path:lower():match("%.mesh$") then d.open("Mesh",path)
        else edit() end
    end
    local function folder()
        d.dialog("New folder","",function(name)
            local dest = files.join(dir,name)
            files.writable(dest)
            if fs.exists(dest) then error("Name in use",0) end
            assert(fs.makeDirectory(dest))
            app.refresh()
        end,"Create")
    end
    local function rename()
        local src = current()
        d.dialog("Rename",items[selected].name,function(name)
            files.transfer(fs,src,files.join(dir,name),true)
            app.refresh()
        end,"Rename")
    end
    local function copy() d.clipboard = {path=current()} end
    local function cut() d.clipboard = {path=current(),move=true} end
    local function paste()
        local clip = d.clipboard
        if not clip then return d.dialog("Clipboard is empty") end
        local dst = files.join(dir,clip.path:match("[^/]+$"))
        if dst:sub(1,#clip.path+1) == clip.path .. "/" then error("Invalid destination",0) end
        files.transfer(fs,clip.path,dst,clip.move)
        if clip.move then
            d.clipboard = nil
            local other = d.apps[w.name == "Trash" and "Finder" or "Trash"]
            if other then other.app.refresh() end
        end
        app.refresh()
    end
    local function discard()
        local src = current()
        if dir == trash then return d.dialog("Cut and paste to restore") end
        files.writable(src)
        d.dialog("Move to Trash?",nil,function()
            if not fs.exists(trash) then assert(fs.makeDirectory(trash)) end
            files.transfer(fs,src,files.join(trash,src:match("[^/]+$")),true)
            app.refresh()
        end,"Move")
    end
    local function info()
        local path = current()
        d.dialog(path .. (fs.isDirectory(path) and "  Folder" or "  " .. fs.size(path) .. " bytes"))
    end
    local function toggle() icons = not icons offset = 0 d.invalidate(w) end
    app.menus = {
        File={{"Open",open},{"Edit source",edit},{"New folder",folder},{"Get info",info}},
        Edit={{"Rename",rename},{"Copy",copy},{"Cut",cut},{"Paste",paste},{"Move to Trash",discard}},
        View={{"Icons / List",toggle},{"Refresh",app.refresh}},
        Go={{"Back",previous},{"Forward",following},{"Parent",up}}
    }
    for _, place in ipairs(places) do
        local path = place[2]
        table.insert(app.menus.Go,{place[1],function() navigate(path) end})
    end

    function app.draw(v,t)
        sidebar = v.w >= 49 and 14 or 0
        if sidebar > 0 then
            v.fill(1,1,sidebar,v.h,t.side)
            v.text(2,1,"PLACES",t.muted,t.side)
            for i, place in ipairs(places) do
                local bg=dir==place[2] and t.selected or t.side
                if bg~=t.side then v.fill(1,i+1,sidebar,1,bg) end
                v.text(2,i+1,place[1],dir==place[2] and t.accent or t.text,bg)
            end
        end
        local left, width = sidebar+2, v.w-sidebar-2
        v.fill(sidebar+1,1,v.w-sidebar,1,t.toolbar)
        v.text(left,1,"<  >  ^",t.accent,t.toolbar)
        v.text(left+9,1,dir,t.text,t.toolbar,width-18)
        v.text(v.w-8,1,icons and "List" or "Grid",t.accent,t.toolbar)
        v.ui.button(v,t,v.w-3,1,3,"+","selected")
        columns = icons and math.max(1,math.floor(width/14)) or 1
        local cell = math.floor(width/columns)
        stride=icons and 4 or 1
        visible=math.floor((v.h-2)/stride)*columns
        local last=math.max(0,math.ceil((#items-visible)/columns)*columns)
        offset=math.min(last,math.floor(offset/columns)*columns)
        if #items == 0 then v.text(left,3,"Empty folder",t.muted) end
        for i=0,visible-1 do
            local item = items[offset+i+1]
            if not item then break end
            local x = left+i%columns*cell
            local y = 2+math.floor(i/columns)*stride
            local bg = selected == offset+i+1 and t.selected or t.panel
            if bg ~= t.panel then v.fill(x,y,cell,stride,bg) end
            local color = item.folder and t.gold or t.muted
            local icon=d.icons.get(item.folder and "Folder" or "File")
            if icons then
                for line=1,3 do v.text(x+math.floor((cell-5)/2),y+line-1,icon[line],color,bg) end
                v.ui.label(v,t,x,y+3,cell-1,item.name,"center",t.text,bg)
            else
                v.text(x,y,icon[2],color,bg)
                v.text(x+6,y,item.name,t.text,bg,cell-17)
                if not item.size then
                    item.size = item.folder and "Folder" or tostring(fs.size(files.join(dir,item.name))) .. " B"
                end
                v.text(x+cell-10,y,item.size,t.muted,bg,10)
            end
        end
        v.ui.scrollbar(v,t,v.w,2,v.h-2,offset,visible,#items)
        v.text(left,v.h,d.icons.get("Drive")[2],t.accent)
        v.text(left+6,v.h,#items .. " items   " .. free .. " KiB free",t.muted)
    end

    function app.scroll(delta)
        offset = math.max(0,math.min(math.ceil((#items-visible)/columns)*columns,offset-delta*columns))
    end
    function app.touch(x,y,button)
        if x <= sidebar then
            if places[y-1] then navigate(places[y-1][2]) end
            return
        end
        if x==w.w-2 and y>1 and y<w.h-2 and #items>visible then
            offset=math.floor((y-2)/math.max(1,w.h-5)*math.ceil((#items-visible)/columns)+0.5)*columns
            return
        end
        local col = x-sidebar-2
        if y == 1 then
            if col < 2 then previous()
            elseif col < 5 then following()
            elseif col < 8 then up()
            elseif x >= w.w-6 then folder()
            elseif x >= w.w-11 then toggle() end
            return
        end
        if y < 2 or y >= w.h-2 or col < 0 then return end
        local cell = math.floor((w.w-sidebar-4)/columns)
        if col >= cell*columns then return end
        local index = math.floor((y-2)/stride)*columns+math.floor(col/cell)+1
        if index > visible or not items[offset+index] then return end
        selected = offset+index
        if button == 1 then
            local actions={{"Open",open},{"Get info",info},{"Rename",rename},
                {"Copy",copy},{"Cut",cut},{"Paste",paste},{"Move to Trash",discard}}
            if isLua() then
                actions[1]={"Run Lua",runLua}
                table.insert(actions,2,{"Edit source",edit})
            end
            d.menu(w.x+x,w.y+y,actions)
        elseif lastItem == items[selected] and d.time()-lastClick < 0.45 then open()
        else
            lastItem, lastClick = items[selected], d.time()
            d.dragPath=current()
        end
    end
    function app.key(char,code)
        if code == 28 then open()
        elseif code == 14 then up()
        elseif code == 211 then discard()
        elseif code == 60 then rename()
        elseif code == 63 then app.refresh()
        elseif char == 3 then copy()
        elseif char == 24 then cut()
        elseif char == 22 then paste()
        else
            local delta = ({[200]=-columns,[208]=columns,[203]=-1,[205]=1})[code]
            if delta then
                selected = math.max(1,math.min(#items,selected+delta))
                if selected <= offset then offset = selected-1 end
                if selected > offset+visible then offset = math.ceil((selected-visible)/columns)*columns end
            end
        end
    end
    app.refresh()
    return app
end
