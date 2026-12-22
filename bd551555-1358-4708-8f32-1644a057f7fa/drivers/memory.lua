local memory = {}

function memory.getTotal()
    return computer.totalMemory()
end

function memory.getFree()
    return computer.freeMemory()
end

function memory.used()
    return getTotal() - getFree()
end

function memory.usage()
    return (used() / getTotal()) * 100
end

return memory