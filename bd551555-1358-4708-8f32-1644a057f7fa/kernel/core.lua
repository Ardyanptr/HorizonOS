local events = load_module("/kernel/events.lua")
local kernel = {}
local drivers = load_module("/drivers/drivers.lua")
local hardware = drivers.load("hardware")
local display = drivers.load("display")

local function probe(log,device)
    local id=device.address:sub(1,8)
    local kind=device.type
    log.info("bus: "..kind.." "..id)
    local methods=assert(component.methods(device.address))
    local direct,queued=0,0
    for _,fast in pairs(methods) do
        if fast then direct=direct+1 else queued=queued+1 end
    end
    log.ok(id..": "..direct.." direct, "..queued.." queued methods")
    if kind=="filesystem" then
        local fs=assert(component.proxy(device.address))
        log.info(id..": "..(fs.getLabel() or "unlabeled")..(fs.isReadOnly() and " (ro)" or " (rw)"))
        log.ok(string.format("%s: %.0f of %.0f KiB used",id,fs.spaceUsed()/1024,fs.spaceTotal()/1024))
    elseif kind=="gpu" then
        local gpu=assert(component.proxy(device.address))
        local w,h=gpu.maxResolution()
        log.info(string.format("%s: max %dx%d, depth %d",id,w,h,gpu.maxDepth()))
        if gpu.getScreen() then log.ok(id..": screen "..gpu.getScreen():sub(1,8)) end
    elseif kind=="screen" then
        local screen=assert(component.proxy(device.address))
        for _,address in ipairs(screen.getKeyboards()) do
            log.ok(id..": keyboard "..address:sub(1,8))
        end
    end
end

function kernel.start(metadata,log)
    log.info("HorizonOS Core v0.1.0")
    log.ok(string.format("console: %dx%d cells",display.width,display.height))
    log.info(string.format("memory: %.0f KiB physical",computer.totalMemory()/1024))
    log.info(string.format("memory: %.0f KiB available",computer.freeMemory()/1024))
    log.info("bus: enumerating components")
    local devices=hardware.scan()
    local warnings=0
    for _,device in ipairs(devices) do
        local ok,reason=pcall(probe,log,device)
        if not ok then
            warnings=warnings+1
            log.warn(device.type..": "..tostring(reason))
        end
    end
    log.ok("bus: "..#devices.." devices, "..warnings.." probe warnings")
    log.info(string.format("power: %.0f / %.0f energy",computer.energy(),computer.maxEnergy()))
    if metadata then
        log.info("boot: starting installed system")
        local shell=load_module("/system/shell.lua")
        shell.run(metadata,log)
    else
        local diskcheck=load_module("/system/diskcheck.lua")
        local ok,status=diskcheck.run(log)
        if not ok then error("Media check failed: "..tostring(status),0) end
        if status=="skipped" then log.warn("media: check skipped") else log.ok("media: check complete") end
        local launch=load_module("/installer/launch.lua")
        local install=load_module("/installer/install.lua")
        log.finish("installer")
        launch.run(function(config) return install.run(config,display) end)
    end
    while true do events.pull() end
end

return kernel
