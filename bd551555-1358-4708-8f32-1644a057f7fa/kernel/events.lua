local events = {}
local listeners, timers, pending = {}, {}, {}
local clock = computer.uptime
local private = false

-- Lock prompts consume input exclusively, including during derivation yields.
function events.private(callback,...)
    local previous = private
    private = true
    local ok,result = pcall(callback,...)
    private = previous
    if not ok then error(result,0) end
    return result
end

local function sensitive(signal)
    return private and (signal[1]=="key_down" or signal[1]=="key_up" or signal[1]=="clipboard")
end

function events.cancel(token)
    listeners[token], timers[token] = nil, nil
end

function events.listen(name, callback)
    local token = {}
    listeners[token] = {name=name, callback=callback}
    return token
end

function events.timer(delay, callback, repeatTimer)
    assert(delay > 0)
    local token = {}
    timers[token] = {at=clock()+delay, interval=repeatTimer and delay, callback=callback}
    return token
end

local function invoke(token, item, ...)
    local ok, err = pcall(item.callback,...)
    if not ok then
        events.cancel(token)
        events.lastError = tostring(err)
    end
end

function events.dispatch(name,...)
    if not next(listeners) then return end
    local matches = {}
    for token,item in pairs(listeners) do
        if item.name == name then matches[#matches+1]=token end
    end
    for _,token in ipairs(matches) do
        if listeners[token] then invoke(token,listeners[token],name,...) end
    end
end

function events.emit(name,...)
    return computer.pushSignal(name,...)
end

-- A timer wakeup also returns control to the foreground for repainting.
local function pump(timeout)
    local now = clock()
    for _,item in pairs(timers) do
        local wait = math.max(0,item.at-now)
        timeout = timeout and math.min(timeout,wait) or wait
    end
    local signal = table.pack(computer.pullSignal(timeout))
    now = clock()
    local due
    for token,item in pairs(timers) do
        if item.at <= now then
            due=due or {}
            due[#due+1]=token
        end
    end
    for i=1,due and #due or 0 do
        local token=due[i]
        local item=timers[token]
        if item and item.at <= now then
            if item.interval then item.at=now+item.interval else timers[token]=nil end
            invoke(token,item)
        end
    end
    if signal[1] then
        if not sensitive(signal) then events.dispatch(table.unpack(signal,1,signal.n)) end
        return signal
    end
end

function events.pull(timeout)
    local signal = (#pending>0 and table.remove(pending,1)) or pump(timeout)
    if signal then return table.unpack(signal,1,signal.n) end
end

-- Yield during long operations without consuming foreground input.
function events.checkpoint(timeout)
    local signal = pump(timeout or 0)
    if signal and not sensitive(signal) then
        if #pending == 64 then
            table.remove(pending,1)
            events.dropped = (events.dropped or 0)+1
        end
        pending[#pending+1]=signal
    end
end

function events.sleep(seconds)
    local deadline = clock()+seconds
    while clock()<deadline do events.checkpoint(math.max(0,deadline-clock())) end
end

return events
