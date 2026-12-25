local filesystem = {}
local drivers = load_module("/drivers/drivers.lua")
local partition = drivers.load("partition")

-- Count file payloads separately from the backing filesystem's overhead.
local function usage(fs, dir)
    if not fs.exists(dir) then return 0 end
    local entries, err = fs.list(dir)
    if not entries then return nil, err end
    local total = 0
    for _, name in ipairs(entries) do
        local path = dir .. "/" .. name:gsub("/$", "")
        local bytes, reason
        if fs.isDirectory(path) then
            bytes, reason = usage(fs, path)
        else
            bytes, reason = fs.size(path)
        end
        if not bytes then return nil, reason end
        total = total + bytes
    end
    return total
end

-- Share quota and writer state across handles to the same mounted disk.
local mounts = setmetatable({}, {__mode="v"})
function filesystem.mount(fs, metadata)
    local current = mounts[fs.address]
    if current and current.metadata==metadata and current.device==fs then return current end
    local plan, err = partition.decode(metadata)
    if not plan then return nil, err end
    if fs.address ~= plan.address then return nil, "Wrong disk" end
    local drive, totals = {metadata=metadata,device=fs,writers={}}, {}
    function drive.invalidate(volume)
        if volume then totals[volume]=nil else totals={} end
    end

    function drive.account(volume, bytes) totals[volume]=bytes end

    function drive.space(path)
        local volume, reason = partition.resolve(plan, path)
        if not volume then return nil, reason end
        if totals[volume] then return volume.size,totals[volume] end
        local _, dir = partition.resolve(plan, volume.mount)
        local used, failure = usage(fs, dir)
        if not used then return nil, failure end
        totals[volume]=used
        return volume.size, used
    end

    function drive.read(path)
        local volume, file = partition.resolve(plan, path)
        if not volume then return nil, file end
        local handle, reason = fs.open(file, "rb")
        if not handle then return nil, reason end
        local chunks = {}
        while true do
            local chunk, failure = fs.read(handle, 4096)
            if not chunk then
                fs.close(handle)
                if failure then return nil, failure end
                return table.concat(chunks)
            end
            chunks[#chunks + 1] = chunk
        end
    end

    function drive.write(path, data)
        local volume, file = partition.resolve(plan, path)
        if not volume then return nil, file end
        if path == volume.mount or type(data) ~= "string" then
            return nil, "Expected file and data"
        end
        local dir = file:match("^(.*)/")
        if not fs.exists(dir) then
            local ok, reason = fs.makeDirectory(dir)
            if not ok then return nil, reason end
        end
        local proxy = filesystem.proxy(fs,metadata)
        local handle, reason = proxy.open(path,"wb")
        if not handle then return nil,reason end
        local ok, err = proxy.write(handle,data)
        local closed, failure = proxy.close(handle)
        if not ok then return nil,err end
        return closed,failure
    end

    drive.plan = plan
    mounts[fs.address]=drive
    return drive
end

-- Expose the managed partitions through the component-style API used by apps.
function filesystem.proxy(fs, metadata)
    local drive, reason = filesystem.mount(fs,metadata)
    if not drive then return nil, reason end
    local plan = drive.plan
    local proxy = {volumes=plan.volumes, address=fs.address, read=fs.read, isReadOnly=fs.isReadOnly,
        getLabel=fs.getLabel, space=drive.space, writeFile=drive.write}
    local writers = drive.writers
    proxy.invalidate = drive.invalidate

    local function resolve(path)
        local volume, file = partition.resolve(plan, path)
        if not volume then error(file,0) end
        return file, volume
    end

    local function protected(path)
        for _, v in ipairs(plan.volumes) do
            if path == v.mount or v.mount:sub(1,#path+1) == path .. "/" then return true end
        end
        return false
    end

    for _, method in ipairs({"exists","size","list","makeDirectory","isDirectory"}) do
        proxy[method] = function(path)
            local file = resolve(path)
            return fs[method](file)
        end
    end

    function proxy.open(path, mode)
        local file, volume = resolve(path)
        mode = mode or "r"
        if mode == "r" or mode == "rb" then return fs.open(file,mode) end
        if protected(path) then return nil,"Mount point in use" end
        if writers[volume] then return nil,"Partition busy" end
        local limit, used = drive.space(path)
        if not limit then return nil,used end
        if not mode:match("^[wa]b?$") then return nil,"Invalid write mode" end
        local tmp, backup = file..".hos-new", file..".hos-old"
        if fs.exists(tmp) or fs.exists(backup) then return nil,"Recovery file in use" end
        local exists = fs.exists(file)
        local old = 0
        if exists then
            if fs.isDirectory(file) then return nil,"Is a directory" end
            old = fs.size(file)
            if not old then return nil,"Cannot read size" end
        end
        local handle, err = fs.open(tmp,"wb")
        if not handle then return nil,err end
        local writer = {volume=volume,remaining=limit-used+old,base=used-old,bytes=0,
            file=file,tmp=tmp,backup=backup,exists=exists}
        writers[volume], writers[handle] = handle, writer
        if exists and mode:sub(1,1)=="a" then
            local input, failure = fs.open(file,"rb")
            if input then
                while true do
                    local chunk, reason = fs.read(input,4096)
                    if not chunk or chunk=="" then failure=reason break end
                    local ok
                    ok,failure = proxy.write(handle,chunk)
                    if not ok then break end
                end
                fs.close(input)
            end
            if not input or failure or writer.bytes~=old then
                writer.failure=failure or "Incomplete append source"
                return proxy.close(handle)
            end
        end
        return handle
    end

    function proxy.write(handle, data)
        local w = writers[handle]
        if not w then return nil,"Not open for writing" end
        if w.failure then return nil,w.failure end
        if type(data)~="string" or #data>w.remaining then
            w.failure="Invalid data or partition quota exceeded"
            return nil,w.failure
        end
        for i=1,#data,4096 do
            local chunk=data:sub(i,i+4095)
            local called,ok,err=pcall(fs.write,handle,chunk)
            if not called or not ok then
                w.failure=tostring(err or ok or "Write failed")
                return nil,w.failure
            end
        end
        w.remaining,w.bytes=w.remaining-#data,w.bytes+#data
        return true
    end

    function proxy.abort(handle)
        local w=writers[handle]
        if w then w.failure="Write aborted" end
        return proxy.close(handle)
    end

    function proxy.close(handle)
        local w = writers[handle]
        if not w then return fs.close(handle) end
        writers[w.volume],writers[handle]=nil,nil
        drive.invalidate(w.volume)
        local called,ok,err=pcall(fs.close,handle)
        -- Some component versions return no values on a successful close.
        if w.failure or not called or ok==false or err or fs.size(w.tmp)~=w.bytes then
            pcall(fs.remove,w.tmp)
            return nil,w.failure or err or (not called and ok) or "Incomplete write"
        end
        if w.exists and not fs.rename(w.file,w.backup) then
            fs.remove(w.tmp)
            return nil,"Cannot back up original"
        end
        local renamed,result=pcall(fs.rename,w.tmp,w.file)
        if not renamed or not result then
            if w.exists and not fs.rename(w.backup,w.file) then
                return nil,"Original retained at "..w.backup
            end
            fs.remove(w.tmp)
            return nil,"Commit failed"
        end
        if not w.exists or fs.remove(w.backup) then
            drive.account(w.volume,w.base+w.bytes)
        end
        return true
    end

    function proxy.rename(src,dst)
        if protected(src) or protected(dst) then return nil,"Mount point in use" end
        local from, a = resolve(src)
        local to, b = resolve(dst)
        if writers[a] or writers[b] then return nil,"Partition busy" end
        if a ~= b then
            local limit, used = drive.space(dst)
            if not limit then return nil,used end
            local bytes
            if fs.isDirectory(from) then bytes = usage(fs,from) else bytes = fs.size(from) end
            if not bytes or used+bytes > limit then return nil,"Partition quota exceeded" end
        end
        drive.invalidate(a)
        drive.invalidate(b)
        return fs.rename(from,to)
    end

    function proxy.remove(path)
        if protected(path) then return nil,"Mount point in use" end
        local file, volume = resolve(path)
        if writers[volume] then return nil,"Partition busy" end
        drive.invalidate(volume)
        return fs.remove(file)
    end

    function proxy.spaceTotal()
        return plan.capacity - partition.free(plan)
    end

    function proxy.spaceUsed()
        local bytes = 0
        for _, volume in ipairs(plan.volumes) do
            local limit, used = drive.space(volume.mount)
            if not limit then error(used,0) end
            bytes = bytes + used
        end
        return math.max(bytes,proxy.spaceTotal() - (fs.spaceTotal()-fs.spaceUsed()))
    end
    return proxy
end

return filesystem
