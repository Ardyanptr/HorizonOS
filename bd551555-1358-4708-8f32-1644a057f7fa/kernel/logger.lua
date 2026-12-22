local logger = {}
local display = load_module("/drivers/display.lua")

local start = computer.uptime()
local y = 3

function logger.ok(message)
    if y > display.height then
        display.scroll()
        y = display.height
    end
    local timestamp = string.format(
        "[%8.3f]", computer.uptime() - start
    )

    display.text(1, y, timestamp, 0xAAAAAA)
    display.text(11, y, " - OK - ", 0x55E455)
    display.text(19, y, unicode.sub(message,1,display.width-18), 0x666666)

    y = y + 1
end

return logger