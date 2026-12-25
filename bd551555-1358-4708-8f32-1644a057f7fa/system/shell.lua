local events = load_module("/kernel/events.lua")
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
local terminal,bootlog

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
    if terminal then return terminal.output(msg, color) end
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
    if terminal then return terminal.confirm() end
    while true do
        local event, _, char, code = events.pull()
        if event == "key_down" then return char, code end
    end
end

local function prompt()
    local dir = cwd
    if #dir > width - 15 then dir = "..." .. dir:sub(-(width - 18)) end
    local label = dir .. " $ "
    local room = width - #label
    local input, cursor, draft = "", 0, ""
    local index = #history + 1

    local start = 2 + #label
    display.text(2, row, dir, theme.accent)
    display.text(2 + #dir, row, " $ ", theme.prompt)
    local previous = 0
    local function drawInput(offset)
        local visible = input:sub(offset + 1, offset + room)
        display.text(start,row,visible .. string.rep(" ", math.max(0,previous-#visible)),theme.text)
        previous = math.min(room,#visible+1)
    end
    while true do
        local offset = math.max(0, cursor - room + 1)
        drawInput(offset)
        display.text(start + cursor - offset, row, "_", theme.prompt)
        local char, code = key()
        if code == 28 or code == 156 or char == 3 then
            drawInput(offset)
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
local fileutils = load_module("/system/fileutils.lua")

function commands.help()
    line("Browse   ls [-la] [DIR]  cd  pwd  stat")
    line("Files    cat  touch  mkdir  rm  rmdir")
    line("         cp FILE DEST   mv FILE DEST")
    line("Text     head/tail [-n N] FILE")
    line("         grep [-i] TEXT FILE   wc FILE")
    line("System   uname  uptime  free  df  dmesg [filter]")
    line("         devices  hostname  whoami")
    line("Monitor  top  htop  btop   Q to quit")
    line("Desktop  startx  finder  browser  store")
    line("Shell    echo  history  clear  help")
    line("Up/Down recall commands. Ctrl+C cancels.", theme.muted)
end

function commands.dmesg(filter)
    if bootlog then bootlog.dump(line,filter) else fail("No boot log available") end
end

function commands.clear()
    if terminal then return terminal.reset() end
    display.clear(theme.background)
    row = 1
end

function commands.pwd() line(cwd, theme.accent) end
function commands.echo(arg) line(arg) end
function commands.uname() line("HorizonOS 0.1.0", theme.brand) end

function commands.history()
    for i, cmd in ipairs(history) do line(i .. "  " .. cmd) end
end

function commands.cd(arg)
    local dir = path(arg == "" and "/" or arg)
    if not fs.isDirectory(dir) then return fail("Not a directory: " .. dir) end
    cwd = dir
end

function commands.hostname() line("horizon") end
function commands.whoami() line("user") end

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
    local closed, failure=fs.close(handle)
    if closed==false or failure then fail(failure or "Close failed") end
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
            if not terminal and count >= height - 2 then
                display.text(2, row, "More  [Space] continue  [Q] quit", theme.warning)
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
    if fs.volumes then
        for _, volume in ipairs(fs.volumes) do
            local total, used = fs.space(volume.mount)
            if not total then return fail(used) end
            line(string.format("%s  %.1f / %.1f KiB free",volume.mount,
                (total-used)/1024,total/1024))
        end
        return
    end
    local total = fs.spaceTotal()
    line(string.format("/  %.1f / %.1f KiB free", (total - fs.spaceUsed()) / 1024, total / 1024))
end

function commands.devices()
    for _, device in ipairs(hardware.scan()) do
        line(device.address:sub(1, 8) .. "  " .. device.type)
    end
end

local function monitor(mode)
    if terminal then return terminal.monitor(mode) end
    local view=load_module("/system/monitor.lua")(mode)
    local colors={side=theme.border,panel=theme.background,text=theme.text,muted=theme.muted,
        accent=theme.accent,selected=0x244C70}
    local v={w=display.width,h=height,fill=display.fill}
    function v.text(x,y,msg,fg,bg)
        display.background(bg or colors.panel)
        display.text(x,y,msg:sub(1,v.w-x+1),fg)
    end
    local nextSample=computer.uptime()+1
    local redraw=true
    while true do
        if redraw then display.clear(colors.panel) view.draw(v,colors) redraw=false end
        local event,_,c,k=events.pull(math.max(0,nextSample-computer.uptime()))
        if event=="key_down" then
            if view.key(c,k) then break end
            redraw=true
        end
        if computer.uptime()>=nextSample then
            view.sample()
            nextSample=computer.uptime()+1
            redraw=true
        end
    end
    commands.clear()
end
for _,mode in ipairs({"top","htop","btop"}) do
    commands[mode]=function() monitor(mode) end
end

local function execute(input)
    local name, arg = input:match("^%s*(%S+)%s*(.-)%s*$")
    if name and commands[name] then
        if name ~= "cp" and name ~= "mv" and name ~= "grep" then
            arg = arg:match('^"(.*)"$') or arg:match("^'(.*)'$") or arg
        end
        local ok, err = pcall(commands[name], arg)
        if shell.locked then error("Lock screen unavailable",0) end
        if not ok then fail(tostring(err)) end
    elseif name then
        fail(name .. ": command not found")
    end
end

function shell.execute(input, session)
    local previous, previousHistory = cwd, history
    terminal, cwd, history = session, session.cwd, session.history
    local ok, err = pcall(execute, input)
    session.cwd, cwd, terminal, history = cwd, previous, nil, previousHistory
    if not ok then session.output(tostring(err), theme.error) end
end

local function desktop(first,arg,log)
    if terminal then return terminal.launch(first,arg) end
    local ok, err = pcall(function()
        return load_module("/desktop/desktop.lua").run(display, shell, first,arg,log)
    end)
    if shell.locked then error("Lock screen unavailable",0) end
    if not ok then
        if log then log.fail("desktop: "..tostring(err)) end
        local shown = pcall(function()
            load_module("/kernel/crash.lua").show("desktop",err,true)
        end)
        commands.clear()
        if not shown then fail(tostring(err)) end
    else
        commands.clear()
        if err then fail(err) end
    end
end

function commands.startx() desktop() end
commands.desktop = commands.startx
function commands.finder() desktop("Finder") end
function commands.browser(arg) desktop("Browser",arg) end
function commands.store() desktop("Store") end

function shell.run(metadata,log)
    bootlog=log
    if metadata then
        log.info("vfs: creating partition proxy")
        fs = assert(drivers.load("filesystem").proxy(fs,metadata))
        for _,v in ipairs(fs.volumes) do
            local ok,exists=pcall(fs.isDirectory,v.mount)
            if ok and exists then log.ok("vfs: mounted "..v.id.." at "..v.mount)
            elseif v.mount=="/" then error("Root volume missing",0)
            else log.warn("vfs: missing mount directory "..v.mount) end
        end
    end
    shell.fs = fs
    fileutils(commands, fs, path, line, fail, key, theme)
    local names={}
    for name,fn in pairs(commands) do
        assert(type(fn)=="function","Invalid command "..name)
        names[#names+1]=name
    end
    table.sort(names)
    for _,name in ipairs(names) do log.ok("shell: registered "..name) end
    log.ok("shell: "..#names.." commands available")
    if fs.exists("/.horizon-lock") or fs.exists("/.horizon-lock.hde-old") then
        local lock=load_module("/desktop/lock.lua")
        log.info("session: passcode required")
        log.detach()
        events.private(lock.boot,fs,display)
        log.ok("session: unlocked")
        display.clear(theme.background)
    end
    if fs.exists("/.horizon-desktop") then
        log.info("desktop: reading preferences")
        local ok,prefs=pcall(function()
            return load_module("/desktop/preferences.lua").read(fs)
        end)
        if not ok then log.warn("preferences: "..tostring(prefs))
        elseif prefs.startup then
            log.info("desktop: automatic startup enabled")
            desktop(nil,nil,log)
        else log.info("desktop: automatic startup disabled") end
    else log.info("boot: console profile") end
    local nextRow=log.finish("shell")
    if nextRow then
        display.background(theme.background)
        row=math.min(height,nextRow)
        if nextRow>height then display.scroll() end
    else commands.clear() end
    line("HorizonOS - type help for commands, dmesg for boot records.")
    while true do execute(prompt()) end
end

function commands.reboot()
    computer.shutdown(true)
end

return shell
