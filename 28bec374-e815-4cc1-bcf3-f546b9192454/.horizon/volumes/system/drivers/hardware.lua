local hardware = {}

function hardware.scan()
    local devices = {}

    for address, kind in component.list() do
        devices[#devices + 1] = {
            address = address,
            type = kind
        }
    end

    return devices
end

function hardware.get(kind)
    local address = component.list(kind)()

    if address then
        return component.proxy(address)
    end
end

return hardware