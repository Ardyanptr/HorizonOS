local kernel = {}
local drivers = load_module("/drivers/drivers.lua")
local hardware = load_module("/drivers/hardware.lua")
local log = load_module("/kernel/logger.lua")
local diskcheck = load_module("/system/diskcheck.lua")

-- local launch = load_module("/installer/launch.lua")

local shell = load_module("/system/shell.lua")
local display = drivers.load("display")
local timer = drivers.load("timer")

function kernel.start()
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

    local ok, status = diskcheck.run()
    
    display.clear()

    if not ok then
        display.center(5, "Media check failed!", 0xFF0000)
        display.center(7, status, 0xFF0000)
    else
        -- launch.run()
        shell.run()
    end

    while true do
        computer.pullSignal()
    end
end

return kernel