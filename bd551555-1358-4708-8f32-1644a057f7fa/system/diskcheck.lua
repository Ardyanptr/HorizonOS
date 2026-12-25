local events = load_module("/kernel/events.lua")
local diskcheck = {}
local fs = component.proxy(computer.getBootAddress())

local files = {
    "/init.lua",
    "/kernel/core.lua",
    "/kernel/events.lua",
    "/kernel/process.lua",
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

function diskcheck.run(log)
    log.info("media: C skips checks, Enter opens shell")
    for i, path in ipairs(files) do
        log.info("media: checking "..path)
        local bytes=0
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

            bytes=bytes+#data
            local event, _, _, code = events.pull(0)

            if event == "key_down" and code == 0x2E then
                fs.close(handle)
                return true, "skipped"
            elseif event == "key_down" and code == 0x1C then
                fs.close(handle)
                local shell = load_module("/system/shell.lua")
                shell.run(nil,log)
                return false, "shell"
            end
        end

        fs.close(handle)

        log.ok(string.format("media: %d/%d %s (%d B)",i,#files,path,bytes))
    end

    return true, "completed"
end

return diskcheck