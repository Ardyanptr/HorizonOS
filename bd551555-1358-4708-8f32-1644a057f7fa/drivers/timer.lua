local events = load_module("/kernel/events.lua")
local timer = {}

function timer.sleep(seconds)
    events.sleep(seconds)
end

function timer.delay_ms(ms)
    timer.sleep(ms / 1000)
end

function timer.delay_us(us)
    timer.sleep(us / 1000000)
end

function timer.uptime()
    return computer.uptime()
end

return timer