local storage = {}

local function inspect(address)
    local fs = component.proxy(address)
    if fs.isReadOnly() then return end

    local total, used = fs.spaceTotal(), fs.spaceUsed()
    if type(total) ~= "number" or type(used) ~= "number"
        or total == math.huge or used < 0 or used >= total then
        return
    end

    return {
        address = address,
        label = fs.getLabel() or "Unnamed",
        total = total,
        used = used
    }
end

function storage.scan(progress)
    local disks, addresses = {}, {}
    local boot, tmp = computer.getBootAddress(), computer.tmpAddress()
    for address in component.list("filesystem") do
        if address ~= boot and address ~= tmp then
            addresses[#addresses + 1] = address
        end
    end

    table.sort(addresses)
    if progress then progress(0, #addresses) end
    for i, address in ipairs(addresses) do
        -- A drive may disappear while the check is running.
        local ok, fs = pcall(inspect, address)
        if ok and fs then disks[#disks + 1] = fs end
        if progress then progress(i, #addresses) end
    end
    return disks
end

return storage
