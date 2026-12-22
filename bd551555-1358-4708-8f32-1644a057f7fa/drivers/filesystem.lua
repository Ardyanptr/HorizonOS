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

    return drive
end

return filesystem
