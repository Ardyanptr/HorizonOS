local prefs = {}
local file = "/.horizon-desktop"

function prefs.read(fs)
    local defaults = {wall = 1, light = false, startup = false, motion = true}
    if not fs.exists(file) then return defaults end
    local h = fs.open(file, "r")
    if not h then return defaults end
    local data = fs.read(h, 64) or ""
    fs.close(h)
    local wall, light, startup, motion = data:match("^HDE1 ([1-5]) ([01]) ([01]) ([01])$")
    if not wall then return defaults end
    return {wall = tonumber(wall), light = light == "1", startup = startup == "1",
        motion = motion == "1"}
end

function prefs.encode(p)
    local function bit(value) return value and "1" or "0" end
    return table.concat({"HDE1", p.wall, bit(p.light), bit(p.startup), bit(p.motion)}, " ")
end

function prefs.save(fs, p)
    if fs.exists(file) then
        local existing, reason = fs.open(file, "r")
        if not existing then return nil, reason end
        local data = fs.read(existing,64) or ""
        fs.close(existing)
        if not data:match("^HDE1 [1-5] [01] [01] [01]$") then
            return nil, "Preference file already in use"
        end
    end
    local h, err = fs.open(file, "w")
    if not h then return nil, err end
    local ok, reason = fs.write(h, prefs.encode(p))
    fs.close(h)
    return ok, reason
end

return prefs
