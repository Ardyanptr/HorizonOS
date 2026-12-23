local drivers = {}

function drivers.load(name)
    if not drivers[name] then
        drivers[name] = load_module(
            "/drivers/" .. name .. ".lua"
        )
    end

    return drivers[name]
end

return drivers