local launch = {}

local drivers = load_module("/drivers/drivers.lua")
local tui = load_module("/installer/tui.lua")

local display = drivers.load("display")
local timer = drivers.load("timer")
local theme = tui.theme

local pages = load_module("/installer/pages.lua")
local disk_page = load_module("/installer/disk.lua")

local editor = load_module("/installer/partition.lua")
local volumes = drivers.load("partition")

local duration = 0.24
local frameTime = 1 / 20

local method, target, partition, summary = 5, 6, 7, 8

local function configuration(selected)
    local config = {}
    for i = 2, target do
        local page = pages[i]
        config[page.key] = (page.values or page.items)[selected[i]]
    end
    local fs = pages[target].devices[selected[target]]
    if config.method == "Manual" then
        config.plan = selected.editor.plan
        config.metadata = volumes.encode(config.plan)
        config.partition = volumes.resolve(config.plan, "/")
    else
        config.plan, config.metadata = disk_page.plan(fs)
    end
    config.bytes = fs.free - volumes.free(config.plan)
    return config
end

local function review(selected, x, y, w, h, text, muted)
    local config = configuration(selected)
    local fs = pages[target].devices[selected[target]]
    local lines = {
        {"Language", config.language},
        {"Keyboard", config.keyboard},
        {"Profile", config.profile},
        {"Method", config.method},
        {"Disk", disk_page.summary(fs, config.bytes)}
    }
    if h < 14 then
        lines = {
            {config.language, config.keyboard},
            {config.profile, config.method},
            {"Disk", disk_page.summary(fs, config.bytes)}
        }
    end
    if config.partition then
        lines[#lines + 1] = {"Partitions", tostring(#config.plan.volumes)}
    end
    local spacing = h >= 20 and 2 or 1
    local first = y + (h >= 15 and 5 or 4)
    for i, line in ipairs(lines) do
        local row = first + (i - 1) * spacing
        display.text(x + 3, row, line[1], muted)
        display.text(x + w - 3 - unicode.len(line[2]), row, line[2], text)
    end
end

local function draw(step, selected, move, t, firstFrame)
    local w = math.min(72, display.width - 2)
    local h = math.min(26, display.height - 1)
    local x = math.floor((display.width - w) / 2) + 1
    local y = math.floor((display.height - h) / 2) + 1
    local footer = y + h - 4
    local page = pages[step]
    local rows = {}

    local text, accent, muted = theme.text, theme.accent, theme.muted

    if move ~= 0 and step <= #pages then
        if firstFrame then
            display.erase(x + 1, y + 2, w - 2, h - 6)
        end
        local fade = 0.25 + 0.75 * t
        text = tui.blend(theme.background, text, fade)
        accent = tui.blend(theme.background, accent, fade)
        muted = tui.blend(theme.background, muted, fade)
        local distance = move
        if selected[method] == 1 and ((step == summary and move == 1)
            or (step == target and move == -1)) then
            distance = move * 2
        end
        tui.progress(x + 3, y + 1, w - 6, (step - distance * (1 - t)) / #pages)
    elseif move == 0 then
        accent = tui.blend(theme.text, accent, t)
    end

    if step > #pages then
        accent = tui.blend(theme.background, accent, t)
        muted = tui.blend(theme.background, muted, t)
        local mid = math.floor(display.height / 2)
        display.center(mid, "Configuration ready", accent)
        display.center(mid + 2, "No disk changes were made.", muted)
        return
    end

    if step == 1 then
        local size = math.min(20, 2 * (h - 9), 2 * math.floor((w - 2) / 4))
        local top = y + 2 + math.floor((h - 9 - size / 2) / 2)
        if firstFrame then
            display.logo(math.floor((display.width - size * 2) / 2) + 1,
                top * 2 - 1, size * 2, size, theme.accent)
        end
        display.center(top + size / 2 + 1, page.title, text)
    elseif step == partition then
        editor.draw(display, tui, selected.editor, x, y, w, h, text, accent)
    else
        display.center(y + 3, page.title, text)
        local spacing = h >= 20 and 3 or (h >= 15 and 2 or 1)
        local first = y + 5 + math.floor((h - 15) / 3)
        if step == summary then
            review(selected, x, y, w, h, text, muted)
        elseif step == target and #page.items == 0 then
            display.center(first, "No writable disk with free space", text)
            display.center(first + 2, "Connect a disk and retry.", muted)
        elseif page.items then
            local items = page.items
            if step == method then
                local hint = selected[method] == 1 and "Use all available space"
                    or "Plan logical partitions"
                display.text(x + 3, first + 2 * spacing, hint, muted)
            end
            if page.key == "profile" and w < 45 then
                items = {"Minimal - CLI only", "Desktop - CLI + GUI"}
            end
            local offset = 0
            if step == target and #items > 3 then
                offset = page.offset
                items = {items[offset + 1], items[offset + 2]}
                items[#items + 1] = "More disks  " .. (offset / 2 + 1)
                    .. "/" .. math.ceil(#page.items / 2)
            end
            rows = tui.list(x + 3, first, w - 6, items,
                selected[step] - offset, spacing, accent, text)
        end
    end

    if move == 0 then return nil, nil, rows end
    local backColor = step == 1 and theme.border or theme.text
    local nextColor = theme.accent
    if move < 0 then backColor = tui.blend(theme.accent, backColor, t) end
    if move > 0 then nextColor = tui.blend(theme.text, nextColor, t) end
    local back = tui.button(x + 3, footer, 10, 3, "Back",
        backColor)
    local label = "Next"
    if step == target and #page.items == 0 then label = "Retry" end
    local forward = tui.button(x + w - 13, footer, 10, 3, label, nextColor)
    return back, forward, rows
end

function launch.run()
    local step = 1
    local selected = {1, 1, 1, 1, 1, 1, 1}
    local w = math.min(72, display.width - 2)
    local h = math.min(26, display.height - 1)
    local left = math.floor((display.width - w) / 2) + 1
    local top = math.floor((display.height - h) / 2) + 1
    display.clear(theme.background)
    tui.panel(left, top, w, h)

    local function scan()
        local page = pages[target]
        local previous = page.values and page.values[selected[target]]
        page.items, page.values, page.devices = disk_page.check(display, tui, left, top, w, h)
        selected[target] = 1
        for i, address in ipairs(page.values) do
            if address == previous then selected[target] = i end
        end
        page.offset = #page.items > 3 and math.floor((selected[target] - 1) / 2) * 2 or 0
    end

    local back, forward, rows
    local direction, started, nextFrame
    local function render(firstFrame)
        local now = timer.uptime()
        local elapsed = (now - started) / (direction == 0 and 0.16 or duration)
        local left, right, items = draw(step, selected, direction,
            tui.ease(elapsed), firstFrame)
        if left then back, forward = left, right end
        rows = items
        nextFrame = elapsed < 1 and now + frameTime or nil
    end

    local function animate(move)
        direction = move
        started = timer.uptime()
        render(true)
    end

    animate(1)
    local lastMove = -1

    while true do
        if nextFrame and timer.uptime() >= nextFrame then render(false) end
        if step > #pages and not nextFrame then
            return configuration(selected)
        end

        local timeout
        if nextFrame then
            timeout = math.max(0, nextFrame - timer.uptime())
        end

        local event, _, x, y = computer.pullSignal(timeout)

        if step > #pages then event = nil end

        local move = 0
        local choice
        
        if event == "touch" then
            if tui.touch(back, x, y) then move = -1 end
            if tui.touch(forward, x, y) then move = 1 end
            for i, row in ipairs(rows) do
                if tui.touch(row, x, y) then
                    choice = i
                    if step == target then
                        local page = pages[target]
                        if #page.items > 3 and i == #rows then
                            choice = page.offset + 3
                            if choice > #page.items then choice = 1 end
                        else
                            choice = page.offset + i
                        end
                    end
                end
            end
        elseif event == "key_down" then
            if y == 203 then move = -1 end
            if y == 205 or y == 28 then move = 1 end
            
            if #rows > 0 and selected[step] then
                if y == 200 then
                    choice = math.max(1, selected[step] - 1)
                elseif y == 208 then
                    choice = math.min(#pages[step].items, selected[step] + 1)
                end
            end
        end

        if step == partition and editor.input(display, tui, selected.editor, event, x, y) then
            nextFrame = nil
            display.erase(left + 1, top + 1, w - 2, h - 2)
            tui.panel(left, top, w, h)
            back, forward, rows = draw(step, selected, 1, 1, true)
        elseif step == partition and move == 1 and not volumes.resolve(selected.editor.plan, "/") then
            selected.editor.error = "A root mount (/) is required"
            nextFrame = nil
            back, forward, rows = draw(step, selected, 1, 1, true)
        elseif choice and pages[step].items[choice] and (event == "touch" or choice ~= selected[step]) then
            if step == method then
                display.erase(left + 1, top + 2, w - 2, h - 6)
            end
            if step == target then
                local page = pages[target]
                if #page.items > 3 then
                    page.offset = math.floor((choice - 1) / 2) * 2
                    display.erase(left + 1, top + 2, w - 2, h - 6)
                end
            end
            selected[step] = choice
            -- Finish any interrupted navigation before pulsing the selected row.
            if direction ~= 0 and nextFrame then draw(step, selected, direction, 1, false) end
            animate(0)
        elseif move ~= 0 and step + move >= 1 and timer.uptime() - lastMove >= 0.15 then
            lastMove = timer.uptime()
            if step == method and move == 1 then
                scan()
                step = target
            elseif step == target and move == 1 then
                local fs = pages[target].devices[selected[target]]
                if not fs then
                    scan()
                elseif selected[method] == 1 then
                    step = summary
                else
                    local state = selected.editor
                    if not state or state.plan.address ~= fs.address or state.plan.capacity ~= fs.free then
                        selected.editor = {plan = volumes.new(fs.address, fs.free), index = 1}
                    end
                    step = partition
                end
            elseif step == summary and move == -1 and selected[method] == 1 then
                step = target
            else
                step = step + move
            end
            if step > #pages then display.clear(theme.background) end
            animate(move)
        end
    end
end

return launch
