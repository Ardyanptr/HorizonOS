local boot = computer.getBootAddress()
local fs = component.proxy(boot)
local function read(path)
    local handle = assert(fs.open(path, "r"))
    local chunks = {}
    while true do
        local chunk, err = fs.read(handle, 4096)
        if not chunk then
            fs.close(handle)
            if err then error(err,0) end
            break
        end
        chunks[#chunks+1] = chunk
    end
    return table.concat(chunks)
end

-- The firmware reads /init.lua directly. Resolve subsequent modules using
-- the installed mount table, even if /drivers lives on a separate volume.
local plan, partition, metadata
function load_module(path)
    local file = path
    if plan then
        local volume, resolved = partition.resolve(plan,path)
        if not volume then error(resolved,0) end
        file = resolved
    end
    return assert(load(read(file), "=" .. path))()
end
if fs.exists("/.horizon/partitions") then
    metadata = read("/.horizon/partitions")
    partition = load_module("/.horizon/partition.lua")
    plan = assert(partition.decode(metadata))
    assert(plan.address == boot,"Partition table belongs to a different disk")
end

local crash = load_module("/kernel/crash.lua")
local stage = "kernel initialization"
local ok, reason = pcall(function()
    local kernel = load_module("/kernel/core.lua")
    stage = "kernel runtime"
    kernel.start(metadata)
end)
if not ok then
    local shown = pcall(crash.show,stage,reason,false)
    if not shown then error(reason,0) end
end
