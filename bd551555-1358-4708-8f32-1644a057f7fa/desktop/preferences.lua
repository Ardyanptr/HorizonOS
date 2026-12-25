local prefs = {}
local file = "/.horizon-desktop"

local function decode(data)
    local row = data:match("^HDE1 ([1-5] [01] [01] [01])$")
    if row then data = "HDE2 " .. row .. " 0 0 1" end
    local wall, light, startup, motion, eco, software, network =
        data:match("^HDE2 ([1-5]) ([01]) ([01]) ([01]) ([01]) ([01]) ([01])$")
    if not wall then return end
    return {wall=tonumber(wall),light=light=="1",startup=startup=="1",motion=motion=="1",
        lowPower=eco=="1",software=software=="1",network=network=="1"}
end

function prefs.read(fs)
    local defaults = decode("HDE2 1 0 0 1 0 0 1")
    if not fs.exists(file) then return defaults end
    local h = fs.open(file, "r")
    if not h then return defaults end
    local data = fs.read(h, 64) or ""
    fs.close(h)
    return decode(data) or defaults
end

function prefs.encode(p)
    local function bit(value) return value and "1" or "0" end
    return table.concat({"HDE2",p.wall,bit(p.light),bit(p.startup),bit(p.motion),
        bit(p.lowPower),bit(p.software),bit(p.network~=false)}, " ")
end

function prefs.save(fs,p)
    if fs.exists(file) then
        local existing, reason = fs.open(file,"r")
        if not existing then return nil,reason end
        local data = fs.read(existing,64) or ""
        fs.close(existing)
        if not decode(data) then return nil,"Preference file already in use" end
    end
    local h, err = fs.open(file,"w")
    if not h then return nil,err end
    local ok, reason = fs.write(h,prefs.encode(p))
    local closed, failure=fs.close(h)
    if closed==false or failure then return nil,failure or "Close failed" end
    return ok,reason
end
return prefs
