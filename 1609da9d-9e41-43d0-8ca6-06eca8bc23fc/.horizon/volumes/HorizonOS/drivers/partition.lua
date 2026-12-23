local partition = {}

local function positive(n)
    return type(n) == "number" and n > 0 and n < math.huge and n % 1 == 0
end

local function valid(path)
    if type(path) ~= "string" or path:sub(1, 1) ~= "/" then return false end
    if path == "/" then return true end
    if path:sub(-1) == "/" or path:find("//", 1, true) then return false end
    for part in path:gmatch("[^/]+") do
        if part == "." or part == ".." or part:find("%c") or part:find(string.char(92),1,true) then
            return false
        end
    end
    return true
end

function partition.new(address, capacity)
    if type(address) ~= "string" or not address:match("^[%w-]+$")
        or not positive(capacity) then return nil, "Invalid disk" end
    return {address = address, capacity = capacity, volumes = {}}
end

function partition.free(plan)
    local remaining = plan.capacity
    for _, volume in ipairs(plan.volumes) do
        remaining = remaining - volume.size
    end
    return remaining
end

-- IDs stay stable when a mount point changes.
function partition.set(plan, id, mount, size)
    if type(id) ~= "string" or not id:match("^[A-Za-z][A-Za-z0-9_-]*$")
        or not valid(mount) or mount:find("%s") or not positive(size) then
        return nil, "Invalid partition"
    end
    local index, available = #plan.volumes + 1, partition.free(plan)
    for i, volume in ipairs(plan.volumes) do
        if volume.id == id then
            index, available = i, available + volume.size
        elseif volume.mount == mount then
            return nil, "Mount point already used"
        end
    end
    if size > available then return nil, "Insufficient space" end
    plan.volumes[index] = {id = id, mount = mount, size = size}
    return true
end

function partition.remove(plan, id)
    for i, volume in ipairs(plan.volumes) do
        if volume.id == id then return table.remove(plan.volumes, i) end
    end
    return nil, "Unknown partition"
end

function partition.resolve(plan, path)
    if not valid(path) then return nil, "Invalid path" end
    local best
    for _, volume in ipairs(plan.volumes) do
        local mount = volume.mount
        if (mount == "/" or path == mount or path:sub(1, #mount + 1) == mount .. "/")
            and (not best or #mount > #best.mount) then best = volume end
    end
    if not best then return nil, "No matching mount" end
    local suffix = best.mount == "/" and path or path:sub(#best.mount + 1)
    if suffix == "/" then suffix = "" end
    return best, "/.horizon/volumes/" .. best.id .. suffix
end

-- Plain data, never evaluated as Lua.
function partition.encode(plan)
    local lines = {"HOS1 " .. plan.address .. " " .. plan.capacity}
    for _, v in ipairs(plan.volumes) do
        lines[#lines + 1] = v.id .. " " .. v.mount .. " " .. v.size
    end
    return table.concat(lines, "\n") .. "\n"
end

function partition.decode(data)
    local address, capacity, body = data:match("^HOS1 ([%w-]+) (%d+)\n(.*)$")
    local plan = partition.new(address, tonumber(capacity))
    if not plan then return nil, "Invalid partition header" end
    local seen = {}
    for line in body:gmatch("([^\n]+)") do
        local id, mount, size = line:match("^(%S+) (%S+) (%d+)$")
        if not id or seen[id] then return nil, "Invalid partition entry" end
        local ok, err = partition.set(plan, id, mount, tonumber(size))
        if not ok then return nil, err end
        seen[id] = true
    end
    if not partition.resolve(plan, "/") then return nil, "Missing root" end
    return plan
end

return partition
