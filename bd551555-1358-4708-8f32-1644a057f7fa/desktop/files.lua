local files = {}

function files.join(dir, name)
    if not name or name == "" or name == "." or name == ".." or name:find("[/%c]") or name:find("\\",1,true) then
        error("Invalid name",0)
    end
    return (dir == "/" and "" or dir) .. "/" .. name
end

function files.parent(path)
    local dir = path:match("^(.*)/")
    return dir and dir ~= "" and dir or "/"
end

function files.writable(path)
    local root = path:lower():match("^/([^/]+)")
    if not root or root == "init.lua" or root == ".horizon-desktop" or root == ".horizon"
        or root == "drivers" or root == "kernel" or root == "system" or root == "installer"
        or root == "applications" or root == "desktop" or root == "libraries" then
        error("Protected system path",0)
    end
end

function files.read(fs, path, limit)
    limit = limit or 16384
    if fs.size(path) > limit then error("File exceeds " .. limit/1024 .. " KiB",0) end
    local handle = assert(fs.open(path,"rb"))
    local chunks = {}
    while true do
        local chunk, err = fs.read(handle,4096)
        if not chunk or chunk == "" then
            fs.close(handle)
            if err then error(err,0) end
            break
        end
        chunks[#chunks+1] = chunk
    end
    local data=table.concat(chunks)
    if data:find("%z") then error("Binary file",0) end
    return data
end

function files.transfer(fs, src, dst, move, depth)
    files.writable(dst)
    if fs.exists(dst) then error("Destination already exists",0) end
    if move then
        files.writable(src)
        assert(fs.rename(src,dst))
        return
    end
    if fs.isDirectory(src) then
        depth = depth or 0
        local prefix = src:lower() .. "/"
        if dst:lower():sub(1,#prefix) == prefix then error("Cannot copy into itself",0) end
        if depth >= 24 then error("Folder nesting limit reached",0) end
        local entries = assert(fs.list(src))
        assert(fs.makeDirectory(dst))
        for _, entry in ipairs(entries) do
            local name = entry:gsub("/$","")
            files.transfer(fs,files.join(src,name),files.join(dst,name),false,depth+1)
        end
        return
    end
    local input = assert(fs.open(src,"rb"))
    local output, err = fs.open(dst,"wb")
    if not output then fs.close(input) error(err,0) end
    local ok, reason = pcall(function()
        while true do
            local chunk, failure = fs.read(input,4096)
            if failure then error(failure,0) end
            if not chunk or chunk == "" then break end
            assert(fs.write(output,chunk))
        end
    end)
    fs.close(input)
    local closed, failure=fs.close(output)
    if closed==false or failure then ok,reason=false,failure or "Close failed" end
    if not ok then fs.remove(dst) error(reason,0) end
end

function files.save(fs, path, text, replace)
    files.writable(path)
    local tmp, backup = path .. ".hde-new", path .. ".hde-old"
    if fs.exists(tmp) or fs.exists(backup) then error("Backup path in use",0) end
    if fs.exists(path) and (not replace or fs.isDirectory(path)) then error("Name already in use",0) end
    -- Lock recovery recognizes its own .hde-old backup during boot.
    if fs.writeFile and path~="/.horizon-lock" then
        assert(fs.writeFile(path,text))
        return
    end
    local h = assert(fs.open(tmp,"wb"))
    local ok, err = fs.write(h,text)
    local closed, failure=fs.close(h)
    if closed==false or failure then ok,err=false,failure or "Close failed" end
    if not ok then fs.remove(tmp) error(err,0) end
    local exists = fs.exists(path)
    if exists and not fs.rename(path,backup) then fs.remove(tmp) error("Cannot back up file",0) end
    if not fs.rename(tmp,path) then
        if exists then fs.rename(backup,path) end
        fs.remove(tmp)
        error("Save failed",0)
    end
    if exists then fs.remove(backup) end
end

return files
