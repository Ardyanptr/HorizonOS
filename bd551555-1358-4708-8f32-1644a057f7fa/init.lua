local boot = computer.getBootAddress()
local fs = component.proxy(boot)
function load_module(path)
    local handle = assert(fs.open(path, "r"))
    local source = ""
    while true do
        local chunk = fs.read(handle, 4096)
        if not chunk then
            break
        end
        source = source .. chunk
    end
    fs.close(handle)
    return assert(load(source, "=" .. path))()
end
local kernel = load_module("/kernel/core.lua")
kernel.start()