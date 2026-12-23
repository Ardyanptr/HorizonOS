local timer = {}

function timer.sleep(seconds)
    local start = computer.uptime() + seconds

    while computer.uptime() < start do
        computer.pullSignal(start - computer.uptime())
    end
end

function timer.delay_ms(ms)
    time.sleep(ms / 1000)
end

function timer.delay_us(us)
    time.sleep(us / 1000000)
end

function timer.uptime()
    return computer.uptime()
end

return timer