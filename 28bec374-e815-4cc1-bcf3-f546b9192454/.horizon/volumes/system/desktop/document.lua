-- Shared file handling and edit history for document windows.
return function(d,w,extension,decode,encode)
    local files=load_module("/desktop/files.lua")
    local app={}
    local path, saved, history, index

    local function update()
        app.data=history[index]
        app.dirty=app.data~=saved
        w.title=(app.dirty and "* " or "") .. (path and path:match("[^/]+$") or w.name)
        d.invalidate(w)
    end

    function app.open(name)
        local data=decode(name~="" and files.read(d.fs,name,65536) or nil,name)
        path=name~="" and name or nil
        saved,history,index=data,{data},1
        update()
        if app.reset then app.reset() end
    end

    function app.change(data,merge)
        while #history>index do table.remove(history) end
        if not merge or index==1 or history[index]==saved then index=index+1 end
        history[index]=data
        if index>48 then table.remove(history,1) index=index-1 end
        update()
    end

    function app.undo()
        if index>1 then index=index-1 update() end
    end
    function app.redo()
        if index<#history then index=index+1 update() end
    end

    local function suffix()
        return app.extension and app.extension(path) or extension
    end
    local function save(name,replace)
        local extension=suffix()
        if name:sub(1,1)~="/" or name:find("//",1,true) or name:sub(-1)=="/" then
            error("Enter an absolute file path",0)
        end
        for part in name:gmatch("[^/]+") do files.join("/",part) end
        if name:lower():sub(-#extension)~=extension then name=name..extension end
        local text=encode(app.data,name)
        if #text>65536 then error("Document exceeds 64 KiB",0) end
        files.save(d.fs,name,text,replace)
        path,saved=name,app.data
        update()
        if d.apps.Finder then d.apps.Finder.app.refresh() end
    end

    function app.saveAs()
        local ext=suffix()
        local initial=path or "/"
        if app.extension and path then initial=path:gsub("%.[^./]+$","")..ext end
        d.dialog("Save as "..ext,initial,function(name) save(name,false) end,"Save")
    end
    function app.save()
        if path and (not app.extension or path:lower():sub(-#suffix())==suffix()) then save(path,true) else app.saveAs() end
    end
    function app.new() d.open(w.name,"") end
    function app.shortcut(char)
        if char==19 then app.save()
        elseif char==26 then app.undo()
        elseif char==25 then app.redo()
        else return false end
        return true
    end
    app.menus={File={{"New "..w.name,app.new},{"Save",app.save},{"Save As",app.saveAs}},
        Edit={{"Undo",app.undo},{"Redo",app.redo}}}
    return app
end
