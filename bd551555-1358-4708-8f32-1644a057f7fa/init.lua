local start=computer.uptime()
local trace,console
local early={}
local function report(level,msg)
    if trace then trace.write(level,msg)
    elseif early then early[#early+1]={level,msg,computer.uptime()} end
end
local boot = computer.getBootAddress()
local fs = component.proxy(boot)
report("OK","firmware: boot disk "..boot)
report("INFO","runtime: ".._VERSION)
local function read(path)
    local handle,reason = fs.open(path, "r")
    if not handle then error(path..": "..tostring(reason),0) end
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
    local data=table.concat(chunks)
    if trace or early then report("OK","read: "..#data.." B / "..#chunks.." blocks "..path) end
    return data
end

-- The firmware reads /init.lua directly. Resolve subsequent modules using
-- the installed mount table, even if /drivers lives on a separate volume.
local plan, partition, metadata
local function initialize(path)
    local tracing=trace or early
    local before=tracing and computer.uptime()
    if tracing then report("INFO","load: "..path) end
    local file = path
    if plan then
        local volume, resolved = partition.resolve(plan,path)
        if not volume then error(resolved,0) end
        file = resolved
    end
    local chunk=assert(load(read(file), "=" .. path))
    if not tracing then return chunk() end
    report("OK","compiled: "..path)
    local result=chunk()
    report("OK",string.format("init: %s (%.1f ms)",path,1000*(computer.uptime()-before)))
    return result
end
-- Bootstrap before the virtual filesystem is available.
local cache = setmetatable({}, {__mode="v"})
local pinned, loading = {}, {}
modules = {}
function load_module(path)
    if cache[path] ~= nil then return cache[path] end
    if loading[path] then error("Circular dependency: "..path,0) end
    loading[path] = true
    local ok, value = pcall(initialize,path)
    loading[path] = nil
    if not ok then error(value,0) end
    if value == nil then value = true end
    cache[path] = value
    if path:match("^/drivers/") or path=="/kernel/events.lua" then pinned[path]=value end
    return value
end
function modules.lazy(path)
    return function() return load_module(path) end
end
function modules.unload(path)
    if pinned[path] or loading[path] then return false end
    cache[path]=nil
    return true
end

if fs.exists("/.horizon/partitions") then
    report("INFO","storage: reading mount table")
    metadata = read("/.horizon/partitions")
    partition = load_module("/.horizon/partition.lua")
    plan = assert(partition.decode(metadata))
    -- The bootstrap copy may differ from an updated driver. Keep separate keys.
    assert(plan.address == boot,"Partition table belongs to a different disk")
    report("OK","storage: disk identity verified")
    for _,v in ipairs(plan.volumes) do
        report("INFO",string.format("volume: %s at %s (%d KiB)",v.id,v.mount,math.floor(v.size/1024)))
    end
else
    report("INFO","storage: installation media")
end

console=load_module("/drivers/display.lua")
trace=load_module("/kernel/logger.lua")(console,start)
for _,event in ipairs(early) do trace.write(event[1],event[2],event[3]) end
early=nil
function trace.finish(target)
    if not trace then return end
    trace.ok(string.format("boot: %s ready in %.3f s",target,computer.uptime()-start))
    local row=trace.detach()
    trace,console=nil,nil
    return row
end
local crash = load_module("/kernel/crash.lua")
local stage = "kernel initialization"
local ok, reason = pcall(function()
    local kernel = load_module("/kernel/core.lua")
    stage = "kernel runtime"
    kernel.start(metadata,trace)
end)
if not ok then
    if trace then pcall(trace.fail,tostring(reason)) end
    local shown = pcall(crash.show,stage,reason,false)
    if not shown then error(reason,0) end
end
