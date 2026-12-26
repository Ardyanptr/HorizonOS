return function(d,w,start)
    local files = load_module("/desktop/files.lua")
    local app, fs = {}, d.fs
    local rows, path, x, y, top, left, size
    local function title()
        w.title = (app.dirty and "* " or "") .. (path and path:match("[^/]+$") or "Untitled")
        d.invalidate(w)
    end
    function app.open(file)
        local data = file ~= "" and files.read(fs,file) or ""
        local lines = {}
        for text in (data .. "\n"):gmatch("(.-)\n") do
            if #lines >= 1024 then error("Editor limit is 1024 lines",0) end
            lines[#lines+1] = text
        end
        rows, path, size = lines, file ~= "" and file or nil, #data
        x,y,top,left,app.dirty = 0,1,1,0,false
        title()
    end
    local function save(file, replace)
        files.save(fs,file,table.concat(rows,"\n"),replace)
        path, app.dirty = file,false
        title()
        if d.apps.Finder then d.apps.Finder.app.refresh() end
    end
    local function saveAs()
        d.dialog("Save as (absolute path)",path or "/",function(name)
            if name:sub(1,1) ~= "/" or name:find("//",1,true) or name:find("\\",1,true)
                or name:sub(-1) == "/" then error("Invalid path",0) end
            for part in name:gmatch("[^/]+") do files.join("/",part) end
            save(name,false)
        end,"Save")
    end
    local function commit()
        if path then save(path,true) else saveAs() end
    end
    local function new() d.open("Editor","") end
    app.menus = {File={{"Save",commit},{"Save As",saveAs}},Edit={{"New document",new}}}
    local function follow()
        top = math.max(1,math.min(y,math.max(top,y-w.h+4)))
        left = math.max(0,math.min(x,math.max(left,x-w.w+6)))
    end
    app.resize=follow
    function app.draw(v,t)
        for i=top,math.min(#rows,top+v.h-2) do
            local text = rows[i]:gsub("[\r\t]"," ")
            local row = i-top+1
            v.text(2,row,unicode.sub(text,left+1),t.text,t.panel,v.w-2)
            if i == y and x-left < v.w-2 then
                local c = unicode.sub(text,x+1,x+1)
                v.text(2+x-left,row,c == "" and " " or c,t.panel,t.accent)
            end
        end
        v.ui.scrollbar(v,t,v.w,1,v.h-1,top-1,v.h-1,#rows)
        v.ui.button(v,t,1,v.h,6,"Save",app.dirty and "selected" or "focused")
        v.ui.button(v,t,7,v.h,10,"Save As","focused")
        v.ui.label(v,t,18,v.h,v.w-18,"Ln "..y.."  Col "..(x+1),"right",t.muted)
    end
    function app.scroll(delta) top = math.max(1,math.min(#rows,top-delta)) end
    function app.touch(a,b)
        if b == w.h-2 then
            if a <= 6 then commit() elseif a <= 16 then saveAs() end
        elseif b >= 1 and b < w.h-2 then
            y = math.min(#rows,top+b-1)
            x = math.max(0,math.min(unicode.len(rows[y]),left+a-2))
        end
    end
    function app.key(char,code)
        local row = rows[y]
        local n = unicode.len(row)
        if char == 19 then commit() return end
        if code == 203 then x = math.max(0,x-1)
        elseif code == 205 then x = math.min(n,x+1)
        elseif code == 199 then x = 0
        elseif code == 207 then x = n
        elseif code == 200 or code == 208 then
            y = math.max(1,math.min(#rows,y+(code == 200 and -1 or 1)))
            x = math.min(x,unicode.len(rows[y]))
        else
            local before, after = unicode.sub(row,1,x),unicode.sub(row,x+1)
            if code == 14 then
                if x > 0 then
                    rows[y] = (x == 1 and "" or unicode.sub(row,1,x-1)) .. after
                    x = x-1
                elseif y > 1 then
                    x = unicode.len(rows[y-1])
                    table.remove(rows,y)
                    y = y-1
                    rows[y] = rows[y] .. row
                else return end
            elseif code == 211 then
                if x < n then rows[y] = before .. unicode.sub(row,x+2)
                elseif y < #rows then rows[y] = row .. table.remove(rows,y+1)
                else return end
            elseif size >= 16384 then return d.dialog("Editor limit is 16 KiB")
            elseif code == 28 and #rows < 1024 then
                rows[y] = before
                table.insert(rows,y+1,after)
                y,x = y+1,0
            elseif char >= 32 and char <= 126 then
                rows[y] = before .. string.char(char) .. after
                x = x+1
            else return end
            if code == 14 or code == 211 then
                size = #table.concat(rows,"\n")
            else
                size = size + 1
            end
            app.dirty = true
            title()
        end
        follow()
    end
    app.open(start or "")
    return app
end
