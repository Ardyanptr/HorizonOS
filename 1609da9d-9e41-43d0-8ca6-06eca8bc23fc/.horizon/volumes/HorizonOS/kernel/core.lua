local kernel = {}
local drivers = load_module("/drivers/drivers.lua")
local hardware = load_module("/drivers/hardware.lua")
local log = load_module("/kernel/logger.lua")
local display = drivers.load("display")

function kernel.start(metadata)
    display.clear()
    display.text(1, 1, "HorizonOS Core v0.1.0")

    log.ok("Module loader initialized")
    log.ok("Display driver initialized")

    for address, kind in component.list() do
        log.ok(kind .. " detected: " .. address:sub(1, 8))
    end

    local total = computer.totalMemory() / 1024
    local free = computer.freeMemory() / 1024

    log.ok(string.format("Physical memory: %.0f KiB", total))
    log.ok(string.format("Available memory: %.0f KiB", free))
    log.ok("Kernel initialized")

    if metadata then
        local shell = load_module("/system/shell.lua")
        shell.run(metadata)
    else
        local diskcheck = load_module("/system/diskcheck.lua")
        local ok, status = diskcheck.run()
        if not ok then error("Media check failed: " .. tostring(status),0) end
        local launch = load_module("/installer/launch.lua")
        local install = load_module("/installer/install.lua")
        launch.run(function(config) return install.run(config,display) end)
    end

    while true do
        computer.pullSignal()
    end
end

return kernel