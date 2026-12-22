local shell = {}
local drivers = load_module("/drivers/drivers.lua")
local display = drivers.load("display")
local hardware = drivers.load("hardware")
local timer = drivers.load("timer")
local theme = load_module("/system/theme.lua")
local fs = component.proxy(computer.getBootAddress())

local width, height = display.width - 2, display.height
local cwd, row = "/", 1
local history = {}

local function path(name)
    if name:sub(1, 1) ~= "/" then name = cwd .. "/" .. name end
    local parts = {}
    for part in name:gmatch("[^/]+") do
        if part == ".." then
            if #parts > 0 then table.remove(parts) end
        elseif part ~= "." then
            parts[#parts + 1] = part
        end
    end
    return "/" .. table.concat(parts, "/")
end

local function advance()
    if row == height then display.scroll() else row = row + 1 end
end

local function line(msg, color)
    msg = msg:gsub("\t", "    "):gsub("%c", "")
    repeat
        display.text(2, row, unicode.sub(msg, 1, width), color or theme.text)
        advance()
        msg = unicode.sub(msg, width + 1)
    until msg == ""
end

local function fail(msg)
    line(msg or "Operation failed", theme.error)
end

local function key()
    while true do
        local event, _, char, code = computer.pullSignal()
        if event == "key_down" then return char, code end
    end
end

local function prompt()
    local prefix = "user@horizon"
    local dir = cwd
    if #dir > width - #prefix - 15 then dir = "..." .. dir:sub(-(width - #prefix - 18)) end
    local label = prefix .. ":" .. dir .. "$ "
    local room = width - #label
    local input, cursor, draft = "", 0, ""
    local index = #history + 1

    while true do
        display.erase(2, row, width, 1)
        display.text(2, row, prefix, theme.accent)
        display.text(2 + #prefix, row, ":" .. dir .. "$ ", theme.muted)
        local offset = math.max(0, cursor - room + 1)
        local start = 2 + #label
        display.text(start, row, input:sub(offset + 1, offset + room), theme.text)
        display.text(start + cursor - offset, row, "_", theme.accent)
        local char, code = key()
        if code == 28 or code == 156 or char == 3 then
            display.erase(start, row, room, 1)
            display.text(start, row, input:sub(offset + 1, offset + room), theme.text)
            advance()
            if char == 3 then return "" end
            if input ~= "" and history[#history] ~= input then
                history[#history + 1] = input
                if #history > 32 then table.remove(history, 1) end
            end
            return input
        elseif code == 200 or code == 208 then
            if index > #history then draft = input end
            index = math.max(1, math.min(#history + 1, index + (code == 200 and -1 or 1)))
            input = history[index] or draft
            cursor = #input
        elseif code == 203 then cursor = math.max(0, cursor - 1)
        elseif code == 205 then cursor = math.min(#input, cursor + 1)
        elseif code == 199 then cursor = 0
        elseif code == 207 then cursor = #input
        elseif code == 14 and cursor > 0 then
            input = input:sub(1, cursor - 1) .. input:sub(cursor + 1)
            cursor = cursor - 1
        elseif code == 211 then
            input = input:sub(1, cursor) .. input:sub(cursor + 2)
        elseif char >= 32 and char <= 126 and #input < 512 then
            input = input:sub(1, cursor) .. string.char(char) .. input:sub(cursor + 1)
            cursor = cursor + 1
        end
    end
end

local commands = {}

function commands.help()
    line("Files    ls [path]   cd [path]   pwd", theme.accent)
    line("         cat FILE    touch FILE   mkdir DIR")
    line("System   uname   uptime   free   df   devices", theme.accent)
    line("Shell    echo TEXT   history   clear   help")
    line("Up/Down recall commands. Ctrl+C cancels.", theme.muted)
end

function commands.clear()
    display.clear(theme.background)
    row = 1
end

function commands.pwd() line(cwd) end
function commands.echo(arg) line(arg) end
function commands.uname() line("HorizonOS 0.1.0") end

function commands.history()
    for i, cmd in ipairs(history) do line(i .. "  " .. cmd) end
end

function commands.cd(arg)
    local dir = path(arg == "" and "/" or arg)
    if not fs.isDirectory(dir) then return fail("Not a directory: " .. dir) end
    cwd = dir
end

function commands.ls(arg)
    local entries, err = fs.list(path(arg))
    if not entries then return fail(err) end
    table.sort(entries)
    for _, name in ipairs(entries) do
        line(name, name:sub(-1) == "/" and theme.accent or theme.text)
    end
end

function commands.mkdir(arg)
    if arg == "" then return fail("Usage: mkdir DIR") end
    local ok, err = fs.makeDirectory(path(arg))
    if not ok then fail(err) end
end

function commands.touch(arg)
    if arg == "" then return fail("Usage: touch FILE") end
    local file = path(arg)
    if fs.exists(file) then return fail("Already exists: " .. file) end
    local handle, err = fs.open(file, "a")
    if not handle then return fail(err) end
    fs.close(handle)
end

local function showFile(handle)
    local pending, count = "", 0
    while true do
        local chunk, err = fs.read(handle, 1024)
        if err then return fail(err) end
        -- Keep arbitrary binary data out of the terminal.
        if chunk then pending = pending .. chunk:gsub("[^ -~\t\r\n]", "?") end
        while #pending > 0 do
            local stop = pending:find("\n", 1, true)
            if not stop and #pending <= width and chunk then break end
            if count >= height - 2 then
                display.text(2, row, "More  [Space] continue  [Q] quit", theme.accent)
                local char = key()
                display.erase(2, row, width, 1)
                if char == 113 or char == 81 or char == 3 then return end
                count = 0
            end
            local n = math.min(width, stop and stop - 1 or #pending)
            line(pending:sub(1, n))
            pending = pending:sub(n + (stop == n + 1 and 2 or 1))
            count = count + 1
        end
        if not chunk then return end
    end
end

function commands.cat(arg)
    if arg == "" then return fail("Usage: cat FILE") end
    local handle, err = fs.open(path(arg), "r")
    if not handle then return fail(err) end
    local ok, reason = pcall(showFile, handle)
    fs.close(handle)
    if not ok then fail(reason) end
end

function commands.uptime()
    local t = math.floor(timer.uptime())
    line(string.format("%dh %02dm %02ds", math.floor(t / 3600), math.floor(t / 60) % 60, t % 60))
end

function commands.free()
    line(string.format("RAM  %.1f / %.1f KiB free", computer.freeMemory() / 1024,
        computer.totalMemory() / 1024))
end

function commands.df()
    local total = fs.spaceTotal()
    line(string.format("/  %.1f / %.1f KiB free", (total - fs.spaceUsed()) / 1024, total / 1024))
end

function commands.devices()
    for _, device in ipairs(hardware.scan()) do
        line(device.address:sub(1, 8) .. "  " .. device.type)
    end
end

function shell.run()
    commands.clear()
    line("HorizonOS  /  Shell", theme.accent)
    line("Type help for commands.", theme.muted)
    advance()
    while true do
        local name, arg = prompt():match("^%s*(%S+)%s*(.-)%s*$")
        if name and commands[name] then
            local ok, err = pcall(commands[name], arg)
            if not ok then fail(tostring(err)) end
        elseif name then
            fail(name .. ": command not found")
        end
    end
end

return shell
