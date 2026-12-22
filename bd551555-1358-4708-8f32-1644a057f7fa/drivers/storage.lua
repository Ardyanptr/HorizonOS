local storage = {}

function storage.scan()
    local disks = {}

    for address in component.list("filesystem") do
        local fs = component.proxy(address)

        if address ~= computer.getBootAddress()
            and address ~= computer.tmpAddress()
            and not fs.isReadOnly() then

            disks[#disks + 1] = {
                address = address,
                label = fs.getLabel() or "Unnamed",
                total = fs.spaceTotal(),
                used = fs.spaceUsed()
            }
        end
    end

    return disks
end

return storage