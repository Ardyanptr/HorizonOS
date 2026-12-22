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

function filesystem.mount(fs, metadata)
    local plan, err = partition.decode(metadata)
    if not plan then return nil, err end
    if fs.address ~= plan.address then return nil, "Wrong disk" end
    local drive = {}

    function drive.space(path)
        local volume, reason = partition.resolve(plan, path)
        if not volume then return nil, reason end
        local _, dir = partition.resolve(plan, volume.mount)
        local used, failure = usage(fs, dir)
        if not used then return nil, failure end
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
        local limit, used = drive.space(path)
        if not limit then return nil, used end
        local old = 0
        if fs.exists(file) then
            if fs.isDirectory(file) then return nil, "Is a directory" end
            old = fs.size(file)
            if not old then return nil, "Cannot read file size" end
        end
        if used - old + #data > limit then return nil, "Quota exceeded" end
        if #data - old > fs.spaceTotal() - fs.spaceUsed() then
            return nil, "Disk full"
        end
        local dir = file:match("^(.*)/")
        if not fs.exists(dir) then
            local ok, reason = fs.makeDirectory(dir)
            if not ok then return nil, reason end
        end
        local handle, reason = fs.open(file, "wb")
        if not handle then return nil, reason end
        local ok, failure = fs.write(handle, data)
        fs.close(handle)
        return ok, failure
    end

    drive.plan = plan
    return drive
end

-- Expose the managed partitions through the component-style API used by apps.
function filesystem.proxy(fs, metadata)
    local drive, reason = filesystem.mount(fs, metadata)
    if not drive then return nil, reason end
    local plan = drive.plan
    local proxy = {volumes=plan.volumes, address=fs.address, read=fs.read, isReadOnly=fs.isReadOnly,
        getLabel=fs.getLabel, space=drive.space}
    local writers = {}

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
        if mode:sub(1,1) == "w" and fs.exists(file) then
            used = used - assert(fs.size(file))
        end
        local handle, err = fs.open(file,mode)
        if not handle then return nil,err end
        writers[volume] = handle
        writers[handle] = {volume=volume,remaining=limit-used}
        return handle
    end

    function proxy.write(handle, data)
        local writer = writers[handle]
        if not writer then return nil,"Not open for writing" end
        if #data > writer.remaining then return nil,"Partition quota exceeded" end
        local ok, err = fs.write(handle,data)
        if ok then writer.remaining = writer.remaining - #data end
        return ok, err
    end

    function proxy.close(handle)
        local writer = writers[handle]
        if writer then writers[writer.volume], writers[handle] = nil, nil end
        return fs.close(handle)
    end

    function proxy.rename(src,dst)
        if protected(src) or protected(dst) then return nil,"Mount point in use" end
        local from, a = resolve(src)
        local to, b = resolve(dst)
        if a ~= b then
            if writers[b] then return nil,"Partition busy" end
            local limit, used = drive.space(dst)
            if not limit then return nil,used end
            local bytes
            if fs.isDirectory(from) then bytes = usage(fs,from) else bytes = fs.size(from) end
            if not bytes or used+bytes > limit then return nil,"Partition quota exceeded" end
        end
        return fs.rename(from,to)
    end

    function proxy.remove(path)
        if protected(path) then return nil,"Mount point in use" end
        local file = resolve(path)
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
