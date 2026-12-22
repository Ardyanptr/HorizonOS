local diskcheck = {}
local display = load_module("/drivers/display.lua")
local fs = component.proxy(computer.getBootAddress())

local files = {
    "/init.lua",
    "/kernel/core.lua",
    "/kernel/logger.lua",
    "/drivers/display.lua",
    "/system/diskcheck.lua",
    "/system/theme.lua",
    "/system/fileutils.lua",
    "/system/shell.lua",
    "/installer/launch.lua",
    "/installer/install.lua",
    "/drivers/partition.lua",
    "/drivers/filesystem.lua"
}

function diskcheck.run()
    local w, h = display.width, display.height
    local barWidth = math.floor(w * 0.6)
    local x = math.floor((w - barWidth) / 2) + 1
    local y = math.floor(h * 0.65)

    display.clear()
    display.logo(
    math.floor((w - 30) / 2) + 1, 5, 30, 20, 0x60A5FA)
    display.center(y + 3, "Press C to skip disk checking")

    display.progress(x, y, barWidth, 0)

    for i, path in ipairs(files) do
        local handle = fs.open(path, "r")

        if not handle then
            return false, "Cannot open " .. path
        end

        while true do
            local data, err = fs.read(handle, 4096)

            if err then
                fs.close(handle)
                return false, err
            end

            if not data then
                break
            end

            local event, _, _, code = computer.pullSignal(0)

            if event == "key_down" and code == 0x2E then
                fs.close(handle)
                return true, "skipped"
            elseif event == "key_down" and code == 0x1C then
                fs.close(handle)
                local shell = load_module("/system/shell.lua")
                shell.run()
                return false, "shell"
            end
        end

        fs.close(handle)

        local progress = i / #files

        display.progress(x, y, barWidth, progress)
        display.center(y + 1, string.format(
            "Checking installation media... %3d%%",
            math.floor(progress * 100)
        ))
    end

    return true, "completed"
end

return diskcheck