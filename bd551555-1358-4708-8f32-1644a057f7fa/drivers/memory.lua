local memory = {}

function memory.getTotal()
    return computer.totalMemory()
end

function memory.getFree()
    return computer.freeMemory()
end

function memory.used()
    return memory.getTotal() - memory.getFree()
end

function memory.usage()
    return memory.used() / memory.getTotal() * 100
end

-- Keep room for input, filesystem operations and error handling.
function memory.reserve()
    return math.min(128 * 1024, math.max(24 * 1024, math.floor(memory.getTotal() / 8)))
end

function memory.available()
    return math.max(0, memory.getFree() - memory.reserve())
end

function memory.reclaim()
    -- Some OpenComputers environments disable explicit garbage collection.
    if type(collectgarbage) == "function" then pcall(collectgarbage, "collect") end
end

return memory
