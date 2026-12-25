-- Small file utilities for the managed boot filesystem.
local function words(raw)
    local args, word, quote = {}, nil, nil
    for i = 1, #raw do
        local c = raw:sub(i, i)
        if quote then
            if c == quote then quote = nil else word = word .. c end
        elseif c == '"' or c == "'" then
            quote = c
            word = word or ""
        elseif c == " " then
            if word then table.insert(args, word) end
            word = nil
        else
            word = (word or "") .. c
        end
    end
    if quote then error("Unclosed quote", 0) end
    if word then table.insert(args, word) end
    return args
end

local function withFile(fs, file, mode, run)
    local handle, err = fs.open(file, mode)
    if not handle then error(err or "Cannot open " .. file, 0) end
    local ok, reason = pcall(run, handle)
    if not ok and mode=='wb' and fs.abort then fs.abort(handle) error(reason,0) end
    local closed, failure=fs.close(handle)
    if closed==false or failure then error(failure or "Close failed",0) end
    if not ok then error(reason, 0) end
end

local function chunks(fs, handle, visit)
    while true do
        local data, err = fs.read(handle, 4096)
        if err then error(err, 0) end
        if not data or data == "" or visit(data) == false then return end
    end
end

local function lines(fs, handle, visit)
    local pending = ""
    local function join(part)
        if #pending + #part > 8192 then error("Line exceeds 8192 bytes", 0) end
        pending = pending .. part
    end
    chunks(fs, handle, function(data)
        local start = 1
        while true do
            local stop = data:find("\n", start, true)
            if not stop then
                join(data:sub(start))
                return
            end
            join(data:sub(start, stop - 1))
            local text = pending
            pending = ""
            if visit(text) == false then return false end
            start = stop + 1
        end
    end)
    if pending ~= "" then visit(pending) end
end

return function(commands, fs, path, line, fail, key, theme)
    local function describe(file, label)
        if fs.isDirectory(file) then
            line("dir           " .. label, theme.accent)
        else
            line(string.format("file %8d %s", assert(fs.size(file)), label))
        end
    end

    function commands.stat(raw)
        local file = path(raw)
        if raw == "" then return fail("Usage: stat FILE") end
        if not fs.exists(file) then return fail("No such path: " .. file) end
        describe(file, file)
    end

    function commands.ls(raw)
        local flags, rest = raw:match("^%-([al]+)%s+(.+)$")
        if raw:match("^%-[al]+$") then flags, rest = raw:sub(2), "" end
        if rest then rest = rest:match('^"(.*)"$') or rest:match("^'(.*)'$") or rest end
        local dir = path(rest or raw)
        local entries, err = fs.list(dir)
        if not entries then return fail(err) end
        table.sort(entries)
        for _, name in ipairs(entries) do
            if name:sub(1, 1) ~= "." or (flags and flags:find("a")) then
                if flags and flags:find("l") then
                    describe(path(dir .. "/" .. name), name)
                else
                    line(name, name:sub(-1) == "/" and theme.accent or theme.text)
                end
            end
        end
    end

    local function protected(file)
        local dir = file:match("^/([^/]+)")
        return file == "/init.lua" or dir == "kernel" or dir == "drivers"
            or dir == "system" or dir == "installer" or dir == "applications" or dir == "desktop" or dir == "libraries"
    end

    local function transfer(raw, move)
        local args = words(raw)
        if #args ~= 2 or args[1] == "" or args[2] == "" then
            return fail("Usage: " .. (move and "mv" or "cp") .. " FILE DEST")
        end
        local src, dst = path(args[1]), path(args[2])
        if not fs.exists(src) or fs.isDirectory(src) then return fail("Expected a file: " .. src) end
        if fs.isDirectory(dst) then dst = path(dst .. "/" .. src:match("[^/]+$")) end
        if fs.exists(dst) then return fail("Already exists: " .. dst) end
        if move then
            if protected(src) then return fail("System path: " .. src) end
            local ok, err = fs.rename(src, dst)
            if not ok then fail(err) end
            return
        end
        withFile(fs, src, "rb", function(input)
            withFile(fs, dst, "wb", function(output)
                chunks(fs, input, function(data)
                    local ok, err = fs.write(output, data)
                    if not ok then error(err or "Copy incomplete", 0) end
                end)
            end)
        end)
    end

    function commands.cp(raw) transfer(raw, false) end
    function commands.mv(raw) transfer(raw, true) end

    local function remove(raw, directory)
        if raw == "" then return fail("Specify a path") end
        local file = path(raw)
        if not fs.exists(file) then return fail("No such path: " .. file) end
        if directory then
            if not fs.isDirectory(file) then return fail("Not a directory") end
            if file == "/" or (path("") .. "/"):sub(1, #file + 1) == file .. "/" then
                return fail("Directory in use")
            end
            local entries, err = fs.list(file)
            if not entries then return fail(err) end
            if next(entries) then return fail("Directory not empty") end
        elseif fs.isDirectory(file) then
            return fail("Use rmdir for empty directories")
        end
        if protected(file) then return fail("System path: " .. file) end
        line("Remove " .. file .. "? [y/N]", theme.warning)
        local char = key()
        if char ~= 89 and char ~= 121 then return line("Cancelled") end
        local ok, err = fs.remove(file)
        if not ok then fail(err) end
    end

    function commands.rm(raw) remove(raw, false) end
    function commands.rmdir(raw) remove(raw, true) end

    function commands.wc(raw)
        if raw == "" then return fail("Usage: wc FILE") end
        local count, total, bytes, inWord = 0, 0, 0, false
        withFile(fs, path(raw), "rb", function(handle)
            chunks(fs, handle, function(data)
                bytes = bytes + #data
                local _, breaks = data:gsub("\n", "")
                count = count + breaks
                for word in data:gmatch("()%S+") do
                    if word ~= 1 or not inWord then total = total + 1 end
                end
                inWord = data:match("%S$") ~= nil
            end)
        end)
        line(string.format("%d %d %d %s", count, total, bytes, raw))
    end

    function commands.grep(raw)
        local args = words(raw)
        local ignore = args[1] == "-i"
        if ignore then table.remove(args, 1) end
        if #args ~= 2 then return fail("Usage: grep [-i] TEXT FILE") end
        local needle = ignore and args[1]:lower() or args[1]
        withFile(fs, path(args[2]), "r", function(handle)
            lines(fs, handle, function(text)
                local match = ignore and text:lower() or text
                if match:find(needle, 1, true) then line(text) end
            end)
        end)
    end

    local function preview(raw, tail)
        local n, name = raw:match("^%-n%s+(%d+)%s+(.+)$")
        if name then name = name:match('^"(.*)"$') or name:match("^'(.*)'$") or name end
        local limit = tonumber(n) or 10
        if raw == "" or (not n and raw:match("^%-n%s")) or limit > 100 then
            return fail("Use [-n 0..100] FILE")
        end
        if limit == 0 then return end
        local queue, bytes = {}, 0
        withFile(fs, path(name or raw), "r", function(handle)
            lines(fs, handle, function(text)
                if not tail then
                    line(text)
                    limit = limit - 1
                    return limit > 0
                end
                if #queue == limit then bytes = bytes - #table.remove(queue, 1) end
                bytes = bytes + #text
                if bytes > 16384 then error("Use a smaller tail count", 0) end
                queue[#queue + 1] = text
            end)
        end)
        for _, text in ipairs(queue) do line(text) end
    end

    function commands.head(raw) preview(raw, false) end
    function commands.tail(raw) preview(raw, true) end
end

