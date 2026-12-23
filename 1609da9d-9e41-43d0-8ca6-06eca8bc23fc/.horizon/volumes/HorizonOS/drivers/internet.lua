local internet = {}
local drivers = load_module("/drivers/drivers.lua")
local hardware = drivers.load("hardware")
local memory = drivers.load("memory")
local timer = drivers.load("timer")

function internet.url(input, secure)
    local url = input:match("^%s*(.-)%s*$")
    if not url:find("://",1,true) then
        if url:match("^[%a][%w+.-]*:") and not url:match("^[%w.-]+:%d+") then
            return nil,"Only HTTP and HTTPS are supported"
        end
        url = "https://" .. url
    end
    local scheme, host = url:match("^(https?)://([^/?#]+)")
    if not host or #url > 1024 or url:find("[%s%c]") or host:find("@",1,true)
        or url:find(string.char(92),1,true) then return nil,"Invalid web address" end
    if secure and scheme ~= "https" then return nil,"Apps require HTTPS" end
    return (url:gsub("#.*$",""))
end

-- A request advances one bounded read per desktop tick.
function internet.request(input, secure)
    local url, reason = internet.url(input,secure)
    if not url then return nil,reason end
    local card = hardware.get("internet")
    if not card then return nil,"No Internet Card" end
    if card.isHttpEnabled and not card.isHttpEnabled() then return nil,"HTTP disabled on card" end
    local limit = math.min(secure and 16384 or 65536,math.floor(memory.available()/8))
    if limit < 1024 then return nil,"Low memory" end
    local handle, err = card.request(url,nil,{["Accept-Encoding"]="identity"})
    if not handle then return nil,err or "Request failed" end
    local parts, deadline, ready, expected = {}, timer.uptime()+20, false, nil
    local job = {url=url,bytes=0}

    function job.close()
        if handle then pcall(function() handle.close() end) end
        handle, parts = nil,nil
    end

    local function step()
        if timer.uptime() >= deadline then error("Request timed out",0) end
        if memory.available() < 8192 then error("Low memory",0) end
        if not ready then
            local connected, failure = handle.finishConnect()
            if failure then error(failure,0) end
            if not connected then return end
            local code, message, headers = handle.response()
            if not code or code < 200 or code >= 300 or code == 206 then
                error("HTTP " .. tostring(code or "?") .. " " .. (message or ""),0)
            end
            for name, value in pairs(headers or {}) do
                if type(value) == "table" then value = value[1] end
                if name:lower() == "content-length" then expected = tonumber(value) end
                if name:lower() == "content-type" then job.mime = tostring(value):lower() end
            end
            if expected and expected > limit then error("Too large (limit " .. limit .. " B)",0) end
            ready = true
        end
        local chunk, failure = handle.read(4096)
        if failure then error(failure,0) end
        if chunk == "" then return end
        if not chunk then
            if expected and job.bytes ~= expected then error("Incomplete download",0) end
            return table.concat(parts)
        end
        job.bytes = job.bytes+#chunk
        if job.bytes > limit then error("Too large (limit " .. limit .. " B)",0) end
        parts[#parts+1] = chunk
    end

    function job.poll()
        local ok, result = pcall(step)
        if ok and not result then return false end
        job.close()
        if not ok then return true,nil,tostring(result) end
        return true,result
    end
    return job
end
return internet
