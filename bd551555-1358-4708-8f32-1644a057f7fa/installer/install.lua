local events = load_module("/kernel/events.lua")
local install = {}
local partition = load_module("/drivers/partition.lua")
local prefs = load_module("/desktop/preferences.lua")
local theme = load_module("/system/theme.lua")

local function withFile(fs, path, mode, fn)
    local handle, err = fs.open(path,mode)
    if not handle then error(path .. ": " .. (err or "open failed"),0) end
    local ok, reason = pcall(fn,handle)
    local closed, failure=fs.close(handle)
    if closed==false or failure then error(failure or "Close failed",0) end
    if not ok then error(reason,0) end
end

-- Read twice, once for copying and once for byte-for-byte verification.
local function stream(source, entry, consume)
    if entry.data then return consume(entry.data) end
    withFile(source,entry.path,"rb",function(handle)
        local total = 0
        while true do
            local chunk, err = source.read(handle,4096)
            if err then error(err,0) end
            if not chunk or chunk == "" then break end
            total = total + #chunk
            if total > entry.size then error("Source changed: " .. entry.path,0) end
            consume(chunk)
        end
        if total ~= entry.size then error("Short read: " .. entry.path,0) end
    end)
end

local function verify(source, target, entry)
    local failure = "Verification failed: " .. entry.dest
    if target.size(entry.dest) ~= entry.size then error(failure,0) end
    local chunks = entry.checkLua and {}
    withFile(target,entry.dest,"rb",function(handle)
        stream(source,entry,function(chunk)
            local offset = 1
            while offset <= #chunk do
                local part = target.read(handle,#chunk-offset+1)
                if not part or #part == 0 or chunk:sub(offset,offset+#part-1) ~= part then
                    error(failure,0)
                end
                if chunks then chunks[#chunks+1] = part end
                offset = offset + #part
            end
        end)
    end)
    if chunks then
        if entry.size == 0 then error("Empty system file: " .. entry.path,0) end
        local fn, err = load(table.concat(chunks),"=" .. entry.path,"t")
        if not fn then error(err,0) end
    end
end

local function prepare(source,target,config)
    if target.isReadOnly() then error("Target is read-only",0) end
    if target.exists("/init.lua") or target.exists("/.horizon") then
        error("Existing boot files. Select another disk.",0)
    end
    local plan = assert(partition.decode(config.metadata))
    if plan.address ~= target.address then error("Disk selection changed",0) end
    local free = target.spaceTotal()-target.spaceUsed()
    if plan.capacity-partition.free(plan) > free then error("Disk space changed. Rescan disks.",0) end

    local entries, dirs, seen, used = {}, {}, {}, {}
    local total = 0
    local function directory(path)
        if not path or path == "" or dirs[path] then return end
        directory(path:match("^(.*)/"))
        dirs[path] = true
        dirs[#dirs+1] = path
    end
    local function add(path,dest,data)
        local size = data and #data or assert(source.size(path))
        directory(dest:match("^(.*)/"))
        total = total + size
        entries[#entries+1] = {path=path,dest=dest,size=size,data=data}
    end
    local function payload(path,data)
        local volume, dest = partition.resolve(plan,path)
        if not volume then error(dest,0) end
        if volume.mount == path then error("Mount conflicts with file: " .. path,0) end
        add(path,dest,data)
        used[volume] = (used[volume] or 0) + entries[#entries].size
        if used[volume] > volume.size then
            error("Partition " .. volume.mount .. " is too small",0)
        end
        seen[path] = entries[#entries]
    end
    -- Leave a directory at each mount point so its parent lists it.
    for _, volume in ipairs(plan.volumes) do
        local mount = volume.mount
        directory("/.horizon/volumes/" .. volume.id)
        if mount ~= "/" then
            local parent, name = mount:match("^(.*)/([^/]+)$")
            local _, dir = partition.resolve(plan,parent == "" and "/" or parent)
            directory(dir .. "/" .. name)
        end
    end
    local function walk(dir,depth)
        if depth > 48 then error("Source directory too deep",0) end
        local names = assert(source.list(dir == "" and "/" or dir))
        table.sort(names)
        for _, name in ipairs(names) do
            name = name:gsub("/$","")
            if name == "" or name == "." or name == ".." or name:find("/",1,true) then
                error("Invalid source entry",0)
            end
            local path = dir .. "/" .. name
            if source.isDirectory(path) then
                local volume, dest = partition.resolve(plan,path)
                if not volume then error(dest,0) end
                directory(dest)
                walk(path,depth+1)
            elseif path ~= "/.horizon-desktop" and path ~= "/.horizon-widgets" and path ~= "/.horizon-layout" and not path:match("^/%.horizon%-lock") then
                payload(path)
            end
        end
    end
    walk("",0)
    local required = {"/init.lua","/kernel/core.lua","/kernel/events.lua","/kernel/process.lua","/kernel/logger.lua","/kernel/crash.lua",
        "/drivers/drivers.lua","/drivers/partition.lua","/drivers/filesystem.lua",
        "/drivers/display.lua","/drivers/hardware.lua","/drivers/timer.lua",
        "/system/shell.lua","/system/monitor.lua","/system/fileutils.lua","/system/theme.lua","/desktop/preferences.lua"}
    if config.profile == "Desktop" then
        for _, file in ipairs({"desktop","controls","manager","shortcuts","icons","compositor","menubar","wallpaper","taskbar","widgets","document","office","lock",
            "theme","window","scanlines","files"}) do
            required[#required+1] = "/desktop/" .. file .. ".lua"
        end
        for _, app in ipairs({"about","tasks","editor","finder","settings","terminal","browser","store","lua","sheets","words","slides","paint",
            "rally","physics","mesh","cut"}) do
            required[#required+1] = "/applications/" .. app .. ".lua"
        end
        required[#required+1] = "/libraries/pbkdf2.lua"
        required[#required+1] = "/libraries/gui.lua"
        required[#required+1] = "/libraries/ppm.lua"
        required[#required+1] = "/drivers/memory.lua"
        required[#required+1] = "/drivers/internet.lua"
        required[#required+1] = "/libraries/web.lua"
        required[#required+1] = "/libraries/userapp.lua"
    end
    for _, path in ipairs(required) do
        if not seen[path] then error("Missing system file: " .. path,0) end
        seen[path].checkLua = true
    end
    local options = prefs.read(source)
    options.startup = config.profile == "Desktop"
    payload("/.horizon-desktop",prefs.encode(options))
    add("partitions","/.horizon/partitions",config.metadata)
    add("settings","/.horizon/settings",table.concat({config.profile,config.language,
        config.keyboard,config.method},"\n") .. "\n")
    add("/drivers/partition.lua","/.horizon/partition.lua")
    entries[#entries].checkLua = true
    add("/init.lua","/.horizon/boot.new")
    entries[#entries].checkLua = true
    if total > free then error("Not enough free space for installation",0) end
    return dirs, entries
end

local function rollback(fs,files,dirs)
    for i=#files,1,-1 do pcall(fs.remove,files[i]) end
    for i=#dirs,1,-1 do
        local ok, list = pcall(fs.list,dirs[i])
        if ok and list and not next(list) then pcall(fs.remove,dirs[i]) end
    end
end

function install.copy(config, progress)
    local boot = computer.getBootAddress()
    if not config.disk or config.disk == boot or config.disk == computer.tmpAddress() then
        error("Invalid installation target",0)
    end
    if not computer.setBootAddress then error("Firmware cannot select a boot disk",0) end
    local source = assert(component.proxy(boot))
    local target = assert(component.proxy(config.disk))
    if target.address ~= config.disk then error("Target disk unavailable",0) end
    local dirs, entries = prepare(source,target,config)
    local createdFiles, createdDirs = {}, {}
    local function write()
        for _, dir in ipairs(dirs) do
            if target.exists(dir) then error("Path already exists: " .. dir,0) end
            assert(target.makeDirectory(dir))
            createdDirs[#createdDirs+1] = dir
        end
        for _, entry in ipairs(entries) do
            progress(entry.path)
            if target.exists(entry.dest) then error("File already exists: " .. entry.dest,0) end
            withFile(target,entry.dest,"wb",function(out)
                createdFiles[#createdFiles+1] = entry.dest
                stream(source,entry,function(chunk) assert(target.write(out,chunk)) end)
            end)
            verify(source,target,entry)
        end
        if target.exists("/init.lua") then error("Boot entry already exists",0) end
        assert(target.rename("/.horizon/boot.new","/init.lua"))
        createdFiles[#createdFiles] = "/init.lua"
        local entry = entries[#entries]
        entry.dest = "/init.lua"
        verify(source,target,entry)
        if computer.getBootAddress() ~= boot then error("Boot address changed",0) end
    end
    local ok, err = pcall(write)
    if not ok then
        rollback(target,createdFiles,createdDirs)
        error(err,0)
    end

    -- Some BIOS versions return no value. Read back the persistent choice.
    local switched, reason = pcall(computer.setBootAddress,config.disk)
    local readable, address = pcall(computer.getBootAddress)
    if readable and address == config.disk then return true end
    if readable and address == boot then
        rollback(target,createdFiles,createdDirs)
    else
        pcall(computer.setBootAddress,boot)
    end
    error(switched and "Firmware did not confirm HDD boot" or tostring(reason),0)
end

function install.run(config, display)
    local w,h = display.width,display.height
    local size = math.min(20, h-3, math.floor(w/2))
    local top = math.max(1,math.floor((h-math.ceil(size/2)-2)/2)+1)
    local row = top+math.ceil(size/2)+1
    display.clear(theme.background)
    display.logo(math.floor((w-size*2)/2)+1,top*2-1,size*2,size,theme.accent)
    local function status(text)
        text = unicode.sub(text,1,w-2)
        local left = math.floor((w-unicode.len(text))/2)
        display.text(1,row,string.rep(" ",left) .. text ..
            string.rep(" ",w-left-unicode.len(text)),theme.text)
    end
    local suffix = " -> " .. config.disk:sub(1,8)
    status("Checking disk" .. suffix)
    local ok, reason = pcall(install.copy,config,function(path)
        local limit = w-#suffix-2
        if unicode.len(path)>limit then path = "..." .. unicode.sub(path,4-limit) end
        status(path .. suffix)
    end)
    if ok then
        status("Verified. Restarting from HDD...")
        computer.shutdown(true)
        return true
    end
    display.clear(theme.background)
    local mid = math.floor(h/2)
    display.center(mid-3,"Installation stopped",theme.error)
    local message = tostring(reason)
    for i=0,3 do
        local part = unicode.sub(message,i*(w-4)+1,(i+1)*(w-4))
        if part ~= "" then display.center(mid-1+i,part,theme.text) end
    end
    display.center(mid+4,"Enter or click to go back",theme.accent)
    while true do
        local event,_,_,code = events.pull()
        if event == "touch" or (event == "key_down" and code == 28) then return false end
    end
end

return install
